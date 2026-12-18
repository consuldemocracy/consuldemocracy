require "rails_helper"

describe ProposalFeedbackController do
  let(:user) { create(:user) }
  let(:proposal_params) do
    {
      translations_attributes: {
        "0" => { title: "More trees", summary: "Greener city", description: "Plant trees" }
      }
    }
  end
  let(:params) { { resource_type: "Proposal", proposal: proposal_params } }

  before do
    sign_in user
    ProposalFeedbackController.cache_store.clear
  end

  describe "POST create" do
    it "requests feedback for the proposal fields" do
      expect(ProposalFeedback::Llm::Client).to receive(:call).with({
        title: "More trees",
        summary: "Greener city",
        description: "Plant trees"
      }).and_return(ProposalFeedback::Llm::Client::Response.new)

      post :create, params: params, format: :js

      expect(response).to be_successful
    end

    it "requests feedback for the first translation with content" do
      proposal_params[:translations_attributes] = {
        "0" => { locale: "en", title: "", summary: "", description: "" },
        "1" => { locale: "es", title: "Más árboles", summary: "", description: "Plantar árboles" }
      }

      expect(ProposalFeedback::Llm::Client).to receive(:call)
                                           .with(hash_including(title: "Más árboles"))
                                           .and_return(ProposalFeedback::Llm::Client::Response.new)

      post :create, params: params, format: :js
    end

    it "requests feedback for the translation being edited" do
      proposal_params[:translations_attributes] = {
        "0" => { locale: "en", title: "More trees", summary: "", description: "" },
        "1" => { locale: "es", title: "Más árboles", summary: "", description: "" }
      }

      expect(ProposalFeedback::Llm::Client).to receive(:call)
                                           .with(hash_including(title: "Más árboles"))
                                           .and_return(ProposalFeedback::Llm::Client::Response.new)

      post :create, params: params.merge(translation_locale: "es"), format: :js
    end

    it "truncates fields longer than a proposal description" do
      proposal_params[:translations_attributes]["0"][:description] = "a" * 7000

      expect(ProposalFeedback::Llm::Client).to receive(:call)
                                           .with(hash_including(description: "a" * 6000))
                                           .and_return(ProposalFeedback::Llm::Client::Response.new)

      post :create, params: params, format: :js
    end

    it "requests feedback for other resource types" do
      expect(ProposalFeedback::Llm::Client).to receive(:call)
                                           .with(hash_including(title: "More trees"))
                                           .and_return(ProposalFeedback::Llm::Client::Response.new)

      post :create, params: { resource_type: "Budget::Investment", budget_investment: proposal_params },
                    format: :js
    end

    it "raises an error when the resource params are missing" do
      expect do
        post :create, params: { resource_type: "Proposal" }, format: :js
      end.to raise_error(ActionController::ParameterMissing)
    end

    context "when rate limit is exceeded" do
      render_views

      before do
        Setting["llm.provider"] = "OpenAI"
        Setting["llm.model"] = "gpt-4o"
        Setting["llm.use_ai_proposal_feedback"] = true
        allow(ProposalFeedback::Llm::Client).to receive(:call)
                                            .and_return(ProposalFeedback::Llm::Client::Response.new)
      end

      it "renders rate limit error message" do
        10.times { post :create, params: params, format: :js }

        post :create, params: params, format: :js

        expect(response).to be_successful
        expect(response.body).to include "Please wait a few minutes before requesting new feedback."
      end

      it "does not affect other users" do
        10.times { post :create, params: params, format: :js }

        sign_in create(:user)
        post :create, params: params, format: :js

        expect(response).to be_successful
        expect(response.body).not_to include "Please wait a few minutes before requesting new feedback."
      end
    end
  end
end
