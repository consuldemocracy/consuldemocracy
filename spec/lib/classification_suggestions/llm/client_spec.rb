require "rails_helper"

describe ClassificationSuggestions::Llm::Client do
  let(:chat) { double("chat") }
  let(:model_info) { double("model", supports?: false) }
  let(:llm_reply) do
    {
      "categories" => ["Culture"],
      "tags" => ["parks"],
      "sdgs" => [{ "code" => "11", "reason" => "Urban greening" }]
    }
  end

  before do
    Setting["llm.provider"] = "OpenAI"
    Setting["llm.model"] = "gpt-4o"
    Setting["llm.use_ai_classification_suggestions"] = true
    Setting["feature.sdg"] = true
    Setting["sdg.process.proposals"] = true

    create(:tag, :category, name: "Culture")

    allow(Llm::Config).to receive(:chat).and_return(chat)
    allow(RubyLLM.models).to receive(:find).and_return(model_info)
    allow(chat).to receive(:with_instructions).and_return(chat)
  end

  def suggest(**args)
    described_class.call(title: "More green spaces", description: "Parks and trees in the centre.", **args)
  end

  def stub_llm_reply(payload)
    allow(chat).to receive(:ask).and_return(double(content: payload))
  end

  def stub_structured_output_support
    allow(model_info).to receive(:supports?).with(:structured_output).and_return(true)
    allow(chat).to receive(:with_schema).and_return(chat)
  end

  describe "suggestions" do
    it "sends the description to the LLM as plain text" do
      stub_llm_reply(llm_reply.to_json)

      suggest(description: "<p>Parks and <strong>trees</strong> in the centre.</p>")

      expect(chat).to have_received(:ask).with(a_string_including("Parks and trees in the centre."))
      expect(chat).to have_received(:ask).with(satisfy { |message| !message.include?("<strong>") })
    end

    it "returns normalized suggestions from a plain JSON reply" do
      stub_llm_reply(llm_reply.to_json)

      result = suggest

      expect(result).to have_attributes(
        categories: ["Culture"],
        tags: ["parks"],
        sdgs: [{ "code" => "11", "reason" => "Urban greening" }],
        errors: []
      )
      expect(chat).to have_received(:with_instructions).with(a_string_including("<locale>"))
      expect(Llm::Config).to have_received(:chat).with(request_timeout: 45)
      expect(chat).to have_received(:ask).once
    end

    it "looks up the configured model for the configured provider" do
      stub_llm_reply(llm_reply.to_json)

      suggest

      expect(RubyLLM.models).to have_received(:find).with("gpt-4o", :openai)
    end

    it "requests structured output when the model supports it" do
      stub_structured_output_support
      stub_llm_reply(llm_reply)

      result = suggest

      expect(result.categories).to eq(["Culture"])
      expect(chat).to have_received(:with_schema) do |schema|
        properties = schema[:properties] || schema["properties"]

        expect(schema).to be_a(Hash)
        expect(schema).not_to have_key(:strict)
        expect(schema).not_to have_key("strict")
        expect(schema[:type] || schema["type"]).to eq("object")
        expect(properties.keys.map(&:to_s)).to include("sdgs")
      end
    end

    it "uses the schema without SDGs when the SDG process is disabled" do
      Setting["sdg.process.proposals"] = false
      stub_structured_output_support
      stub_llm_reply(llm_reply.except("sdgs"))

      result = suggest

      expect(result.sdgs).to eq([])
      expect(chat).to have_received(:with_schema) do |schema|
        properties = schema[:properties] || schema["properties"]

        expect(schema).to be_a(Hash)
        expect(schema).not_to have_key(:strict)
        expect(schema).not_to have_key("strict")
        expect(properties.keys.map(&:to_s)).not_to include("sdgs")
      end
    end

    it "does not suggest tags or SDGs that are already selected" do
      stub_llm_reply(
        {
          "categories" => ["Culture"],
          "tags" => ["parks", "trees"],
          "sdgs" => [{ "code" => "11", "reason" => "Cities" }, { "code" => "3", "reason" => "Health" }]
        }.to_json
      )

      result = suggest(selected_tags: ["Culture", "parks"], selected_sdgs: ["11"])

      expect(result.categories).to eq([])
      expect(result.tags).to eq(["trees"])
      expect(result.sdgs).to eq([{ "code" => "3", "reason" => "Health" }])
    end

    it "tells the LLM that the parent goal of a selected target is already selected" do
      stub_llm_reply(llm_reply.to_json)

      suggest(selected_sdgs: ["11.3"])

      expect(chat).to have_received(:ask).with(
        a_string_matching(%r{<selected_sdgs>\s*11\.3\n11\s*</selected_sdgs>}m)
      )
    end

    it "does not suggest the parent goal of a selected target" do
      stub_llm_reply(llm_reply.to_json)

      result = suggest(selected_sdgs: ["11.3"])

      expect(result.sdgs).to eq([])
    end

    it "does not count parent goals of selected targets toward the SDG cap" do
      stub_llm_reply(llm_reply.to_json)

      result = suggest(selected_sdgs: %w[1.1 2.1 3.1 4.1 5.1])

      expect(result).to have_attributes(
        sdgs: [{ "code" => "11", "reason" => "Urban greening" }],
        sdg_list_full: false
      )
    end

    it "marks the SDG list full from the raw selection when parent goals are implied" do
      stub_llm_reply(llm_reply.to_json)

      result = suggest(selected_sdgs: %w[1.1 2.1 3.1 4.1 5.1 6.1])

      expect(result).to have_attributes(sdgs: [], sdg_list_full: true, errors: [])
    end

    it "does not repeat a parent goal that is already in the selection" do
      stub_llm_reply(llm_reply.to_json)

      suggest(selected_sdgs: ["11", "11.3"])

      expect(chat).to have_received(:ask).with(
        a_string_matching(%r{<selected_sdgs>\s*11\n11\.3\s*</selected_sdgs>}m)
      )
    end

    it "leaves a dotted code alone when its parent goal does not exist" do
      stub_llm_reply(llm_reply.to_json)

      suggest(selected_sdgs: ["99.1"])

      expect(chat).to have_received(:ask).with(
        a_string_matching(%r{<selected_sdgs>\s*99\.1\s*</selected_sdgs>}m)
      )
    end
  end

  describe "skipping the LLM" do
    it "returns an error when the draft is blank" do
      result = suggest(title: "", description: "", summary: "")

      expect(result).to have_attributes(
        categories: [], tags: [], sdgs: [],
        errors: ["Please add a title, summary or description before requesting suggestions."]
      )
      expect(Llm::Config).not_to have_received(:chat)
    end

    it "treats a description holding only empty CKEditor markup as blank" do
      result = suggest(title: "", description: "<p><br></p>", summary: "")

      expect(result).to have_attributes(
        errors: ["Please add a title, summary or description before requesting suggestions."]
      )
      expect(Llm::Config).not_to have_received(:chat)
    end

    it "marks the tag list as full without calling the LLM when SDGs are disabled" do
      Setting["feature.sdg"] = false

      result = suggest(selected_tags: %w[a b c d e f])

      expect(result).to have_attributes(
        categories: [],
        tags: [],
        sdgs: [],
        tag_list_full: true,
        sdg_list_full: false,
        errors: []
      )
      expect(Llm::Config).not_to have_received(:chat)
    end

    it "still asks the LLM for SDGs when the tag list is full and SDGs are enabled" do
      stub_llm_reply(llm_reply.to_json)

      result = suggest(selected_tags: %w[a b c d e f])

      expect(result).to have_attributes(
        categories: [],
        tags: [],
        sdgs: [{ "code" => "11", "reason" => "Urban greening" }],
        tag_list_full: true,
        sdg_list_full: false,
        errors: []
      )
      expect(chat).to have_received(:ask).once
    end

    it "does not suggest SDGs when the SDG list is full" do
      stub_llm_reply(llm_reply.to_json)

      result = suggest(selected_sdgs: %w[1 2 3 4 5 6])

      expect(result).to have_attributes(
        categories: ["Culture"],
        tags: ["parks"],
        sdgs: [],
        tag_list_full: false,
        sdg_list_full: true,
        errors: []
      )
    end

    it "skips the LLM when both the tag and SDG lists are full" do
      result = suggest(selected_tags: %w[a b c d e f], selected_sdgs: %w[1 2 3 4 5 6])

      expect(result).to have_attributes(tag_list_full: true, sdg_list_full: true, errors: [])
      expect(Llm::Config).not_to have_received(:chat)
    end

    it "returns an error when classification suggestions are disabled" do
      Setting["llm.use_ai_classification_suggestions"] = false

      result = suggest

      expect(result).to have_attributes(
        categories: [], tags: [], sdgs: [],
        errors: ["LLM is not properly configured. Please contact an administrator."]
      )
      expect(Llm::Config).not_to have_received(:chat)
    end

    it "returns an error when the LLM is not configured" do
      Setting["llm.provider"] = nil
      Setting["llm.model"] = nil

      result = suggest

      expect(result).to have_attributes(
        categories: [], tags: [], sdgs: [],
        errors: ["LLM is not properly configured. Please contact an administrator."]
      )
      expect(Llm::Config).not_to have_received(:chat)
    end
  end

  describe "errors" do
    it "returns a generic error when the LLM raises" do
      allow(chat).to receive(:ask).and_raise(RubyLLM::Error, "boom")

      result = suggest

      expect(result).to have_attributes(
        categories: [], tags: [], sdgs: [],
        errors: ["Something went wrong generating suggestions. Please try again."]
      )
    end

    it "returns a generic error when the reply is not JSON" do
      stub_llm_reply("not json")

      result = suggest

      expect(result).to have_attributes(
        categories: [], tags: [], sdgs: [],
        errors: ["Something went wrong generating suggestions. Please try again."]
      )
    end
  end
end
