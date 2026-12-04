require "rails_helper"

describe Llm::Config do
  describe ".context" do
    let(:config) { double }
    let(:context_double) { double(config: config) }

    before do
      stub_secrets(llm: { openai_api_key: "1234" })
      allow(config).to receive(:openai_api_key=)
      expect(RubyLLM).to receive(:context).and_yield(config).and_return(context_double)
    end

    it "creates a context with tenant secrets without errors" do
      expect(config).to receive(:openai_api_key=).with("1234")

      expect { Llm::Config.context }.not_to raise_error
    end

    context "google_application_credentials is present" do
      before do
        stub_secrets(
          llm: { openai_api_key: "1234" },
          google_application_credentials: "/tmp/dummy.json"
        )
      end

      let!(:original_google_application_credentials) { ENV["GOOGLE_APPLICATION_CREDENTIALS"] }
      after { ENV["GOOGLE_APPLICATION_CREDENTIALS"] = original_google_application_credentials }

      it "sets GOOGLE_APPLICATION_CREDENTIALS" do
        Llm::Config.context

        expect(ENV["GOOGLE_APPLICATION_CREDENTIALS"]).to eq("/tmp/dummy.json")
      end
    end
  end

  describe ".llm_provider" do
    it "returns the configured provider as a symbol" do
      Setting["llm.provider"] = "OpenAI"

      expect(Llm::Config.llm_provider).to eq(:openai)
    end

    it "returns nil when no provider is configured" do
      Setting["llm.provider"] = nil

      expect(Llm::Config.llm_provider).to be(nil)
    end
  end

  describe ".chat" do
    it "builds the chat for the configured provider and model with the request timeout" do
      Setting["llm.provider"] = "OpenAI"
      Setting["llm.model"] = "gpt-4o"
      context_double = double("context")
      expect(Llm::Config).to receive(:context).with(request_timeout: 5).and_return(context_double)
      expect(context_double).to receive(:chat).with(provider: :openai, model: "gpt-4o").and_return(:chat)

      expect(Llm::Config.chat(request_timeout: 5)).to eq(:chat)
    end
  end

  describe ".context with a request timeout" do
    before { stub_secrets({}) }

    it "sets the request timeout on the context config" do
      expect(Llm::Config.context(request_timeout: 5).config.request_timeout).to eq(5)
    end

    it "keeps the default timeout for later contexts" do
      default_timeout = Llm::Config.context.config.request_timeout

      Llm::Config.context(request_timeout: 5)

      expect(Llm::Config.context.config.request_timeout).to eq(default_timeout)
    end
  end

  describe ".providers" do
    it "maps provider enabled status using configured providers" do
      stub_secrets(llm: { openai_api_key: "1234" })

      providers = Llm::Config.providers

      expect(providers[:OpenAI]).to eq({ enabled: true })
      expect(providers[:DeepSeek]).to eq({ enabled: false })
    end

    it "discards providers with a blank configuration" do
      stub_secrets(llm: { openai_api_key: "" })

      expect(Llm::Config.providers[:OpenAI]).to eq({ enabled: false })
    end

    it "does not enable any providers when the LLM configuration is nil" do
      stub_secrets({})

      expect(Llm::Config.providers.values).to all eq({ enabled: false })
    end
  end

  describe "evaluates provider configuration across different tenants" do
    before do
      stub_secrets(
        llm: {
          openai_api_key: "1234"
        },
        tenants: {
          new_tenant_name: {
            llm: {
              deepseek_api_key: "1234",
              openrouter_api_key: "1234"
            }
          }
        }
      )
    end

    it "enables OpenAI for the default tenant" do
      allow(Tenant).to receive(:current_schema).and_return("public")

      providers = Llm::Config.providers

      expect(providers[:DeepSeek]).to include(enabled: false)
      expect(providers[:OpenRouter]).to include(enabled: false)
      expect(providers[:OpenAI]).to include(enabled: true)
    end

    it "enables DeepSeek and OpenRouter for the new_tenant_name tenant" do
      allow(Tenant).to receive(:current_schema).and_return("new_tenant_name")

      providers = Llm::Config.providers

      expect(providers[:DeepSeek]).to include(enabled: true)
      expect(providers[:OpenRouter]).to include(enabled: true)
      expect(providers[:OpenAI]).to include(enabled: false)
    end
  end
end
