defmodule Drips.GitHubTestHelpers do
  @moduledoc false

  alias Drips.Repositories.GitHub
  alias Drips.Repositories.GitHub.TokenCache

  @keypair_key {__MODULE__, :rsa_keypair}

  def rsa_keypair do
    case :persistent_term.get(@keypair_key, nil) do
      nil ->
        private_key = :public_key.generate_key({:rsa, 2048, 65_537})
        {:RSAPrivateKey, _, modulus, pub_exp, _, _, _, _, _, _, _} = private_key
        public_key = {:RSAPublicKey, modulus, pub_exp}
        pem = :public_key.pem_encode([:public_key.pem_entry_encode(:RSAPrivateKey, private_key)])
        pair = %{private_key: private_key, public_key: public_key, pem: pem}
        :persistent_term.put(@keypair_key, pair)
        pair

      pair ->
        pair
    end
  end

  def configure_github_app(overrides \\ []) do
    previous = Application.get_env(:drips, GitHub)
    %{pem: pem} = rsa_keypair()

    config =
      Keyword.merge(
        [
          app_id: "12345",
          app_slug: "drips-ci",
          client_id: "Iv1.testclientid",
          client_secret: "test-client-secret",
          private_key: pem,
          webhook_secret: "test-webhook-secret",
          req_options: [plug: {Req.Test, GitHub}]
        ],
        overrides
      )

    Application.put_env(:drips, GitHub, config)

    ExUnit.Callbacks.on_exit(fn ->
      if is_nil(previous) do
        Application.delete_env(:drips, GitHub)
      else
        Application.put_env(:drips, GitHub, previous)
      end
    end)

    config
  end

  def seed_cached_token(installation_id) do
    expires_at = DateTime.add(DateTime.utc_now(), 3600, :second) |> DateTime.truncate(:second)
    counter = ExUnit.Callbacks.start_supervised!({Agent, fn -> 0 end})

    Req.Test.stub(GitHub, fn conn ->
      count = Agent.get_and_update(counter, &{&1 + 1, &1 + 1})

      Req.Test.json(conn, %{
        "token" => "ghs_token_#{count}",
        "expires_at" => DateTime.to_iso8601(expires_at)
      })
    end)

    {:ok, "ghs_token_1"} = TokenCache.get_token(installation_id)
    counter
  end
end
