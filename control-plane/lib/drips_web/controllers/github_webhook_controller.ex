defmodule DripsWeb.GitHubWebhookController do
  @moduledoc """
  Receives GitHub App webhooks at `POST /-/webhooks/github`, verifies
  `X-Hub-Signature-256` synchronously against the raw request body, and
  enqueues an idempotent `Oban` job keyed by `X-GitHub-Delivery`.
  """

  use DripsWeb, :controller

  alias Drips.Repositories.GitHub
  alias Drips.Repositories.GitHub.WebhookWorker

  def create(conn, _params) do
    case GitHub.webhook_secret() do
      nil ->
        send_resp(conn, :service_unavailable, "")

      secret ->
        verify_and_enqueue(conn, secret)
    end
  end

  defp verify_and_enqueue(conn, secret) do
    raw_body = conn.assigns[:raw_body] || ""
    signature = conn |> get_req_header("x-hub-signature-256") |> List.first()

    if valid_signature?(raw_body, signature, secret) do
      enqueue_delivery(conn)
    else
      send_resp(conn, :unauthorized, "")
    end
  end

  defp enqueue_delivery(conn) do
    delivery_id = conn |> get_req_header("x-github-delivery") |> List.first()

    if is_binary(delivery_id) and String.trim(delivery_id) != "" do
      event = conn |> get_req_header("x-github-event") |> List.first() || ""

      args = %{
        "delivery_id" => delivery_id,
        "event" => event,
        "payload" => conn.body_params
      }

      case args |> WebhookWorker.new() |> Oban.insert() do
        {:ok, _job} -> send_resp(conn, :accepted, "")
        {:error, _reason} -> send_resp(conn, :internal_server_error, "")
      end
    else
      send_resp(conn, :bad_request, "")
    end
  end

  defp valid_signature?(raw_body, "sha256=" <> provided_hex, secret)
       when is_binary(raw_body) and byte_size(provided_hex) > 0 do
    expected_hex =
      :crypto.mac(:hmac, :sha256, secret, raw_body)
      |> Base.encode16(case: :lower)

    Plug.Crypto.secure_compare(expected_hex, String.downcase(provided_hex))
  end

  defp valid_signature?(_raw_body, _signature, _secret), do: false
end
