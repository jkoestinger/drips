defmodule Drips.Repositories.GitHub.Client do
  @moduledoc """
  HTTP client for the instance-level GitHub App built on `Req`.
  """

  alias Drips.Repositories.GitHub

  @api_base_url "https://api.github.com"
  @oauth_base_url "https://github.com"
  @api_version "2022-11-28"
  @user_agent "drips-control-plane"

  @doc """
  Generates a short-lived RS256 JWT signed with the configured GitHub App private key.
  """
  @spec generate_app_jwt(keyword()) :: {:ok, String.t()} | {:error, term()}
  def generate_app_jwt(opts \\ []) do
    with app_id when is_binary(app_id) <- GitHub.app_id() || {:error, :not_configured},
         pem when is_binary(pem) <- GitHub.private_key() || {:error, :not_configured},
         {:ok, private_key} <- decode_private_key(pem) do
      now =
        case Keyword.get(opts, :now) do
          %DateTime{} = dt -> DateTime.to_unix(dt)
          unix when is_integer(unix) -> unix
          nil -> System.system_time(:second)
        end

      header =
        %{"alg" => "RS256", "typ" => "JWT"}
        |> Jason.encode!()
        |> Base.url_encode64(padding: false)

      payload =
        %{
          "iat" => now - 60,
          "exp" => now + 540,
          "iss" => app_id
        }
        |> Jason.encode!()
        |> Base.url_encode64(padding: false)

      signing_input = "#{header}.#{payload}"

      signature =
        signing_input
        |> :public_key.sign(:sha256, private_key)
        |> Base.url_encode64(padding: false)

      {:ok, "#{signing_input}.#{signature}"}
    end
  end

  @doc """
  Mints a short-lived installation access token via GitHub's App API.
  """
  @spec create_installation_access_token(String.t(), keyword()) ::
          {:ok, %{token: String.t(), expires_at: DateTime.t()}} | {:error, term()}
  def create_installation_access_token(installation_id, opts \\ []) do
    with {:ok, jwt} <- generate_app_jwt(opts),
         {:ok, %Req.Response{status: status, body: body}} when status in 200..299 <-
           api_request(jwt)
           |> Req.post(url: "/app/installations/#{installation_id}/access_tokens"),
         %{"token" => token, "expires_at" => expires_at_str} <- body,
         {:ok, expires_at, _offset} <- DateTime.from_iso8601(expires_at_str) do
      {:ok, %{token: token, expires_at: expires_at}}
    else
      other -> handle_api_error(other, :invalid_response)
    end
  end

  @doc """
  Exchanges an OAuth authorization code for a temporary user access token.
  """
  @spec exchange_oauth_code(String.t()) :: {:ok, String.t()} | {:error, term()}
  def exchange_oauth_code(code) when is_binary(code) do
    with client_id when is_binary(client_id) <- GitHub.client_id() || {:error, :not_configured},
         client_secret when is_binary(client_secret) <-
           GitHub.client_secret() || {:error, :not_configured},
         {:ok, %Req.Response{status: 200, body: %{"access_token" => access_token}}} <-
           oauth_request()
           |> Req.post(
             url: "/login/oauth/access_token",
             json: %{
               client_id: client_id,
               client_secret: client_secret,
               code: code
             }
           ) do
      {:ok, access_token}
    else
      {:ok, %Req.Response{status: status, body: body}} ->
        {:error, {:oauth_exchange_failed, status, body}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Exchanges the OAuth `code` for a temporary user access token, verifies that the
  user has access to `installation_id` via `GET /user/installations`, and discards
  the user token immediately.
  """
  @spec verify_user_installation(String.t(), String.t() | integer()) :: :ok | {:error, term()}
  def verify_user_installation(code, installation_id) do
    target_id = to_string(installation_id)

    with {:ok, user_token} <- exchange_oauth_code(code) do
      check_user_installations(user_token, target_id, "/user/installations?per_page=100")
    end
  end

  @doc """
  Fetches installation metadata using the App JWT.
  """
  @spec get_installation(String.t() | integer()) :: {:ok, map()} | {:error, term()}
  def get_installation(installation_id) do
    with {:ok, jwt} <- generate_app_jwt(),
         {:ok, %Req.Response{status: 200, body: body}} when is_map(body) <-
           api_request(jwt)
           |> Req.get(url: "/app/installations/#{installation_id}") do
      {:ok, body}
    else
      other -> handle_api_error(other, :invalid_response)
    end
  end

  @doc """
  Uninstalls a GitHub App installation, treating `404` as already uninstalled.
  """
  @spec delete_installation(String.t() | integer()) :: :ok | {:error, term()}
  def delete_installation(installation_id) do
    with {:ok, jwt} <- generate_app_jwt(),
         {:ok, %Req.Response{status: status}} when status in [204, 404] <-
           api_request(jwt)
           |> Req.delete(url: "/app/installations/#{installation_id}") do
      :ok
    else
      other -> handle_api_error(other, :invalid_response)
    end
  end

  defp check_user_installations(user_token, target_id, url) do
    case api_request(user_token) |> Req.get(url: url) do
      {:ok, %Req.Response{status: 200, body: %{"installations" => installations}} = resp} ->
        match_or_next_page(installations, resp, user_token, target_id)

      other ->
        handle_api_error(other, :invalid_response)
    end
  end

  defp match_or_next_page(installations, resp, user_token, target_id) do
    if Enum.any?(installations, &(to_string(&1["id"]) == target_id)) do
      :ok
    else
      case next_page_url(resp) do
        nil -> {:error, :installation_not_accessible}
        next_url -> check_user_installations(user_token, target_id, next_url)
      end
    end
  end

  defp next_page_url(%Req.Response{} = resp) do
    resp
    |> Req.Response.get_header("link")
    |> List.first()
    |> parse_next_link()
  end

  defp parse_next_link(nil), do: nil

  defp parse_next_link(link_header) when is_binary(link_header) do
    case Regex.run(~r/<([^>]+)>;\s*rel="next"/, link_header) do
      [_, url] -> url
      _ -> nil
    end
  end

  defp api_request(bearer_token) do
    build_request(@api_base_url, [
      {"accept", "application/vnd.github+json"},
      {"authorization", "Bearer #{bearer_token}"},
      {"user-agent", @user_agent},
      {"x-github-api-version", @api_version}
    ])
  end

  defp oauth_request do
    build_request(@oauth_base_url, [
      {"accept", "application/json"},
      {"user-agent", @user_agent}
    ])
  end

  defp build_request(base_url, headers) do
    [base_url: base_url, headers: headers, retry: false]
    |> Keyword.merge(GitHub.req_options())
    |> Req.new()
  end

  defp handle_api_error({:ok, %Req.Response{status: status, body: body}}, _fallback),
    do: {:error, {:github_api_error, status, body}}

  defp handle_api_error({:error, reason}, _fallback), do: {:error, reason}
  defp handle_api_error(_other, fallback), do: {:error, fallback}

  defp decode_private_key(pem) do
    case :public_key.pem_decode(pem) do
      [entry | _] -> {:ok, :public_key.pem_entry_decode(entry)}
      [] -> {:error, :invalid_private_key}
    end
  rescue
    _ -> {:error, :invalid_private_key}
  end
end
