defmodule Drips.Repositories.GitHub.ClientAndTokenCacheTest do
  use ExUnit.Case, async: false

  alias Drips.GitHubTestHelpers
  alias Drips.Repositories.GitHub
  alias Drips.Repositories.GitHub.Client
  alias Drips.Repositories.GitHub.TokenCache

  setup do
    GitHubTestHelpers.configure_github_app()
    TokenCache.clear()
    :ok
  end

  describe "configuration" do
    test "configured?/0 returns true when all required settings are present and false when any are missing" do
      # Given
      assert GitHub.configured?()

      # When
      Application.put_env(:drips, GitHub, app_id: "12345")

      # Then
      refute GitHub.configured?()
    end
  end

  describe "installation token cache and RS256 App JWT" do
    test "mints an installation token with a valid RS256 App JWT and caches it across calls" do
      # Given
      %{public_key: public_key} = GitHubTestHelpers.rsa_keypair()
      expires_at = DateTime.add(DateTime.utc_now(), 3600, :second) |> DateTime.truncate(:second)
      call_counter = start_supervised!({Agent, fn -> 0 end})

      Req.Test.stub(GitHub, fn conn ->
        Agent.update(call_counter, &(&1 + 1))

        assert conn.method == "POST"
        assert conn.request_path == "/app/installations/4242/access_tokens"

        ["Bearer " <> jwt] = Plug.Conn.get_req_header(conn, "authorization")
        [header_b64, payload_b64, sig_b64] = String.split(jwt, ".")
        header = header_b64 |> Base.url_decode64!(padding: false) |> Jason.decode!()
        payload = payload_b64 |> Base.url_decode64!(padding: false) |> Jason.decode!()
        sig = Base.url_decode64!(sig_b64, padding: false)

        assert header["alg"] == "RS256"
        assert header["typ"] == "JWT"
        assert payload["iss"] == "12345"

        assert :public_key.verify(
                 "#{header_b64}.#{payload_b64}",
                 :sha256,
                 sig,
                 public_key
               )

        Req.Test.json(conn, %{
          "token" => "ghs_cached_token_1",
          "expires_at" => DateTime.to_iso8601(expires_at)
        })
      end)

      # When
      {:ok, first_token} = TokenCache.get_token("4242")
      {:ok, second_token} = TokenCache.get_token("4242")

      # Then
      assert first_token == "ghs_cached_token_1"
      assert second_token == "ghs_cached_token_1"
      assert Agent.get(call_counter, & &1) == 1
    end

    test "refreshes token when within the 5-minute expiry buffer" do
      # Given
      now = ~U[2026-06-01 12:00:00Z]
      # Expires in 6 minutes from `now`
      first_expiry = DateTime.add(now, 360, :second)
      second_expiry = DateTime.add(now, 3960, :second)
      call_counter = start_supervised!({Agent, fn -> 0 end})

      Req.Test.stub(GitHub, fn conn ->
        count = Agent.get_and_update(call_counter, &{&1 + 1, &1 + 1})

        {token, expiry} =
          if count == 1 do
            {"ghs_token_1", first_expiry}
          else
            {"ghs_token_2", second_expiry}
          end

        Req.Test.json(conn, %{
          "token" => token,
          "expires_at" => DateTime.to_iso8601(expiry)
        })
      end)

      # When
      {:ok, t1} = TokenCache.get_token("7777", now: now)
      # 2 minutes later -> only 4 minutes left (< 5-minute buffer)
      {:ok, t2} = TokenCache.get_token("7777", now: DateTime.add(now, 120, :second))

      # Then
      assert t1 == "ghs_token_1"
      assert t2 == "ghs_token_2"
      assert Agent.get(call_counter, & &1) == 2
    end

    test "evict/1 forces a fresh mint on the next call" do
      # Given
      expires_at = DateTime.add(DateTime.utc_now(), 3600, :second) |> DateTime.truncate(:second)
      call_counter = start_supervised!({Agent, fn -> 0 end})

      Req.Test.stub(GitHub, fn conn ->
        count = Agent.get_and_update(call_counter, &{&1 + 1, &1 + 1})

        Req.Test.json(conn, %{
          "token" => "ghs_token_#{count}",
          "expires_at" => DateTime.to_iso8601(expires_at)
        })
      end)

      # When
      {:ok, t1} = TokenCache.get_token("8888")
      :ok = TokenCache.evict("8888")
      {:ok, t2} = TokenCache.get_token("8888")

      # Then
      assert t1 == "ghs_token_1"
      assert t2 == "ghs_token_2"
      assert Agent.get(call_counter, & &1) == 2
    end

    test "does not cache a minted token if evict/1 ran while the mint request was in flight" do
      # Given
      expires_at = DateTime.add(DateTime.utc_now(), 3600, :second) |> DateTime.truncate(:second)
      call_counter = start_supervised!({Agent, fn -> 0 end})

      Req.Test.stub(GitHub, fn conn ->
        count = Agent.get_and_update(call_counter, &{&1 + 1, &1 + 1})

        if count == 1 do
          :ok = TokenCache.evict("9999")
        end

        Req.Test.json(conn, %{
          "token" => "ghs_token_#{count}",
          "expires_at" => DateTime.to_iso8601(expires_at)
        })
      end)

      # When
      {:ok, t1} = TokenCache.get_token("9999")
      {:ok, t2} = TokenCache.get_token("9999")

      # Then
      assert t1 == "ghs_token_1"
      assert t2 == "ghs_token_2"
      assert Agent.get(call_counter, & &1) == 2
    end
  end

  describe "OAuth code exchange and user installation verification" do
    test "succeeds when the exchanged user token has access to the installation_id" do
      # Given
      Req.Test.stub(GitHub, fn conn ->
        case {conn.method, conn.request_path} do
          {"POST", "/login/oauth/access_token"} ->
            Req.Test.json(conn, %{"access_token" => "ghu_temp_user_token"})

          {"GET", "/user/installations"} ->
            assert Plug.Conn.get_req_header(conn, "authorization") == [
                     "Bearer ghu_temp_user_token"
                   ]

            Req.Test.json(conn, %{
              "total_count" => 2,
              "installations" => [%{"id" => 111}, %{"id" => 222}]
            })
        end
      end)

      # When
      result = Client.verify_user_installation("oauth-code-123", "222")

      # Then
      assert result == :ok
    end

    test "fails when the user does not have access to the installation_id" do
      # Given
      Req.Test.stub(GitHub, fn conn ->
        case {conn.method, conn.request_path} do
          {"POST", "/login/oauth/access_token"} ->
            Req.Test.json(conn, %{"access_token" => "ghu_temp_user_token"})

          {"GET", "/user/installations"} ->
            Req.Test.json(conn, %{
              "total_count" => 1,
              "installations" => [%{"id" => 111}]
            })
        end
      end)

      # When
      result = Client.verify_user_installation("oauth-code-123", "999")

      # Then
      assert result == {:error, :installation_not_accessible}
    end

    test "follows Link rel=next pagination to find installation_id on a subsequent page" do
      # Given
      Req.Test.stub(GitHub, fn conn ->
        case {conn.method, conn.request_path, conn.query_string} do
          {"POST", "/login/oauth/access_token", _} ->
            Req.Test.json(conn, %{"access_token" => "ghu_paginated_token"})

          {"GET", "/user/installations", "per_page=100"} ->
            conn
            |> Plug.Conn.put_resp_header(
              "link",
              ~s(<https://api.github.com/user/installations?per_page=100&page=2>; rel="next")
            )
            |> Req.Test.json(%{
              "total_count" => 2,
              "installations" => [%{"id" => 111}]
            })

          {"GET", "/user/installations", "per_page=100&page=2"} ->
            Req.Test.json(conn, %{
              "total_count" => 2,
              "installations" => [%{"id" => 333}]
            })
        end
      end)

      # When
      result = Client.verify_user_installation("oauth-code-page-2", "333")

      # Then
      assert result == :ok
    end
  end

  describe "installation metadata and uninstall" do
    test "get_installation/1 fetches installation metadata using App JWT" do
      # Given
      Req.Test.stub(GitHub, fn conn ->
        assert conn.method == "GET"
        assert conn.request_path == "/app/installations/555"
        assert ["Bearer " <> _jwt] = Plug.Conn.get_req_header(conn, "authorization")

        Req.Test.json(conn, %{
          "id" => 555,
          "account" => %{"id" => 999, "login" => "acme", "type" => "Organization"},
          "repository_selection" => "all",
          "html_url" => "https://github.com/organizations/acme/settings/installations/555"
        })
      end)

      # When
      result = Client.get_installation("555")

      # Then
      assert {:ok, %{"id" => 555, "account" => %{"login" => "acme"}}} = result
    end

    test "delete_installation/1 succeeds on 204 and treats 404 as already uninstalled" do
      # Given
      call_counter = start_supervised!({Agent, fn -> 0 end})

      Req.Test.stub(GitHub, fn conn ->
        assert conn.method == "DELETE"
        assert conn.request_path == "/app/installations/555"
        count = Agent.get_and_update(call_counter, &{&1 + 1, &1 + 1})

        if count == 1 do
          Plug.Conn.send_resp(conn, 204, "")
        else
          Plug.Conn.send_resp(conn, 404, ~s({"message":"Not Found"}))
        end
      end)

      # When
      res_204 = Client.delete_installation("555")
      res_404 = Client.delete_installation("555")

      # Then
      assert res_204 == :ok
      assert res_404 == :ok
    end
  end
end
