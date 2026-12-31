defmodule DripsWeb.GitHubWebhookControllerTest do
  use DripsWeb.ConnCase, async: false
  use Oban.Testing, repo: Drips.Repo

  alias Drips.GitHubTestHelpers
  alias Drips.Repositories.GitHub
  alias Drips.Repositories.GitHub.WebhookWorker

  setup do
    GitHubTestHelpers.configure_github_app(webhook_secret: "super-secret-webhook-key")
    :ok
  end

  defp sign_payload(raw_body, secret \\ "super-secret-webhook-key") do
    digest =
      :crypto.mac(:hmac, :sha256, secret, raw_body)
      |> Base.encode16(case: :lower)

    "sha256=#{digest}"
  end

  describe "POST /-/webhooks/github" do
    test "returns 503 Service Unavailable when webhook secret is not configured", %{conn: conn} do
      # Given
      Application.put_env(:drips, GitHub, webhook_secret: nil)
      body = Jason.encode!(%{"action" => "deleted"})

      # When
      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> put_req_header("x-github-event", "installation")
        |> put_req_header("x-github-delivery", "delivery-503")
        |> post(~p"/-/webhooks/github", body)

      # Then
      assert conn.status == 503
      assert all_enqueued(worker: WebhookWorker) == []
    end

    test "returns 401 Unauthorized when X-Hub-Signature-256 is missing or invalid", %{conn: conn} do
      # Given
      body = Jason.encode!(%{"action" => "deleted"})

      # When
      missing_sig_conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> put_req_header("x-github-event", "installation")
        |> put_req_header("x-github-delivery", "delivery-no-sig")
        |> post(~p"/-/webhooks/github", body)

      invalid_sig_conn =
        build_conn()
        |> put_req_header("content-type", "application/json")
        |> put_req_header("x-github-event", "installation")
        |> put_req_header("x-github-delivery", "delivery-bad-sig")
        |> put_req_header("x-hub-signature-256", sign_payload(body, "wrong-secret"))
        |> post(~p"/-/webhooks/github", body)

      # Then
      assert missing_sig_conn.status == 401
      assert invalid_sig_conn.status == 401
      assert all_enqueued(worker: WebhookWorker) == []
    end

    test "returns 400 Bad Request when X-GitHub-Delivery is missing or blank", %{conn: conn} do
      # Given
      body = Jason.encode!(%{"action" => "deleted"})
      sig = sign_payload(body)

      # When
      missing_conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> put_req_header("x-github-event", "installation")
        |> put_req_header("x-hub-signature-256", sig)
        |> post(~p"/-/webhooks/github", body)

      blank_conn =
        build_conn()
        |> put_req_header("content-type", "application/json")
        |> put_req_header("x-github-event", "installation")
        |> put_req_header("x-github-delivery", "   ")
        |> put_req_header("x-hub-signature-256", sig)
        |> post(~p"/-/webhooks/github", body)

      # Then
      assert missing_conn.status == 400
      assert blank_conn.status == 400
      assert all_enqueued(worker: WebhookWorker) == []
    end

    test "enqueues an idempotent Oban job keyed by X-GitHub-Delivery and returns 202 Accepted", %{
      conn: conn
    } do
      # Given
      payload = %{
        "action" => "suspend",
        "installation" => %{"id" => 9999}
      }

      body = Jason.encode!(payload)
      sig = sign_payload(body)

      # When
      first_conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> put_req_header("x-github-event", "installation")
        |> put_req_header("x-github-delivery", "delivery-unique-1")
        |> put_req_header("x-hub-signature-256", sig)
        |> post(~p"/-/webhooks/github", body)

      duplicate_conn =
        build_conn()
        |> put_req_header("content-type", "application/json")
        |> put_req_header("x-github-event", "installation")
        |> put_req_header("x-github-delivery", "delivery-unique-1")
        |> put_req_header("x-hub-signature-256", sig)
        |> post(~p"/-/webhooks/github", body)

      # Then
      assert first_conn.status == 202
      assert duplicate_conn.status == 202

      jobs = all_enqueued(worker: WebhookWorker)
      assert length(jobs) == 1
      [job] = jobs
      assert job.args["delivery_id"] == "delivery-unique-1"
      assert job.args["event"] == "installation"
      assert job.args["payload"] == payload
    end
  end
end
