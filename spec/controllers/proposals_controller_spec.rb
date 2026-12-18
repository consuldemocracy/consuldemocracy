require "rails_helper"

describe ProposalsController do
  describe "GET index" do
    it "raises an exception when the feature is disabled" do
      Setting["process.proposals"] = false

      expect { get :index }.to raise_exception(FeatureFlags::FeatureDisabled)
    end

    it "does not fail with invalid advanced search date filters" do
      get :index, params: { advanced_search: { date_min: "13/13/2199", date_max: "nope" }}

      expect(response).to have_http_status(:ok)
    end

    it "does not offer to translate proposals hidden by the index filters" do
      published = create(:proposal)
      draft = create(:proposal, :draft)

      get :index

      translation_resources = controller.instance_variable_get(:@remote_translation_resources)

      expect(translation_resources).to include(published)
      expect(translation_resources).not_to include(draft)
    end
  end

  describe "POST vote" do
    render_views

    it "registers the website support and its follow" do
      user = create(:user, :level_three)
      proposal = create(:proposal)
      sign_in user

      post :vote, params: { id: proposal.id }, xhr: true

      expect(response.media_type).to eq "text/javascript"
      expect(proposal.reload.votes_for.where(voter: user).count).to eq 1
      expect(Follow.where(user: user, followable: proposal).count).to eq 1
    end
  end

  describe "PATCH update" do
    it "does not delete other proposal's map location" do
      proposal = create(:proposal)
      other_proposal = create(:proposal, :with_map_location)

      sign_in(proposal.author)

      patch :update, params: {
        proposal: {
          map_location_attributes: { id: other_proposal.map_location.id },
          responsible_name: "Skinny Fingers"
        },
        id: proposal.id
      }

      expect(proposal.reload.responsible_name).to eq "Skinny Fingers"
      expect(other_proposal.reload.map_location).not_to be nil
    end
  end

  describe "locale" do
    it "stores a signed-in user's locale on the website" do
      user = create(:user, locale: "en")
      sign_in user

      get :index, params: { locale: "es" }

      expect(user.reload.locale).to eq "es"
    end
  end

  describe "POST create" do
    it "assigns the responsible name to the proposal" do
      sign_in(create(:user, document_number: "13572468A"))

      post :create, params: {
        proposal: {
          translations_attributes: {
            "0" => {
              locale: "en",
              title: "I'm responsible",
              summary: "I have a document number",
              description: "But you won't see my document number"
            }
          },
          terms_of_service: "1"
        }
      }

      expect(Proposal.last.responsible_name).to eq "13572468A"
    end
  end
end
