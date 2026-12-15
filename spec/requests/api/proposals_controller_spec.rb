require "rails_helper"

describe Api::ProposalsController do
  include OpenapiContract

  let(:client) { create(:api_client) }
  let(:token) { create(:api_token, client: client) }

  def token_headers
    { "Authorization" => "Bearer #{token.plain_token}" }
  end

  def user_headers(external_user_id = "12345", **extra)
    token_headers.merge("X-Client-User" => external_user_id).merge(extra)
  end

  def enable_http_basic
    secrets = Tenant.current_secrets.dup
    secrets.http_basic_auth = true
    secrets.http_basic_username = "staging"
    secrets.http_basic_password = "staging-secret"
    allow(Tenant).to receive(:current_secrets).and_return(secrets)
  end

  def valid_proposal_params
    {
      title: "A great idea",
      summary: "It is a great idea",
      description: "Because I said so",
      responsible_name: "John Snow",
      terms_of_service: "1"
    }
  end

  describe "authentication" do
    it "rejects requests without a token" do
      get "/api/proposals", as: :json

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body["error"]).to be_present
      assert_openapi_conform(status: 401)
    end

    it "rejects requests with an unknown token" do
      get "/api/proposals", headers: { "Authorization" => "Bearer not-a-real-token" }, as: :json

      expect(response).to have_http_status(:unauthorized)
    end

    it "rejects revoked tokens" do
      token.update!(revoked_at: Time.current)

      get "/api/proposals", headers: token_headers, as: :json

      expect(response).to have_http_status(:unauthorized)
    end

    it "rejects expired tokens" do
      token.update!(expires_at: 1.hour.ago)

      get "/api/proposals", headers: token_headers, as: :json

      expect(response).to have_http_status(:unauthorized)
    end

    it "keeps tokens inside the tenant that stored them" do
      tenant = create(:tenant)
      Tenant.switch(tenant.schema) { Setting["feature.proposals"] = true }
      foreign_token = Tenant.switch(tenant.schema) { create(:api_token).plain_token }

      get "/api/proposals", headers: token_headers, as: :json

      expect(response).to have_http_status(:ok)

      host! tenant.host
      get "/api/proposals", headers: token_headers, as: :json

      expect(response).to have_http_status(:unauthorized)

      get "/api/proposals", headers: { "Authorization" => "Bearer #{foreign_token}" }, as: :json

      expect(response).to have_http_status(:ok)

      host! "www.example.com"
      get "/api/proposals", headers: { "Authorization" => "Bearer #{foreign_token}" }, as: :json

      expect(response).to have_http_status(:unauthorized)
    end

    it "does not authenticate a web session" do
      sign_in create(:user, :level_three)

      expect do
        post "/api/proposals", params: { proposal: valid_proposal_params }, as: :json
      end.not_to change(Proposal, :count)

      expect(response).to have_http_status(:unauthorized)
    end

    it "does not authenticate an HTML form session" do
      sign_in create(:user, :level_three)

      expect do
        post "/api/proposals", params: { proposal: valid_proposal_params }
      end.not_to change(Proposal, :count)

      expect(response).to have_http_status(:unauthorized)
      expect(response.media_type).to eq "application/json"
      expect(response.body).not_to include("<html")
    end

    it "does not register a support from a web session" do
      proposal = create(:proposal)
      sign_in create(:user, :level_three)

      expect do
        post "/api/proposals/#{proposal.id}/vote"
      end.not_to change { proposal.reload.cached_votes_up }

      expect(response).to have_http_status(:unauthorized)
      expect(response.media_type).to eq "application/json"
    end

    it "does not let the web session replace the token user" do
      web_user = create(:user, :level_three)
      sign_in web_user

      post "/api/proposals", headers: user_headers,
                             params: { proposal: valid_proposal_params }, as: :json

      expect(response).to have_http_status(:created)
      expect(Proposal.find(response.parsed_body["id"]).author).not_to eq web_user
      expect(Proposal.find(response.parsed_body["id"]).author.external_api_user_id).to eq "12345"
    end

    it "answers JSON without an accept header" do
      get "/api/proposals", headers: token_headers

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq "application/json"
    end

    it "answers JSON to the accept header browsers send" do
      get "/api/proposals", headers: token_headers.merge(
        "Accept" => "text/html,application/xhtml+xml,*/*;q=0.8"
      )

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq "application/json"
      expect(response.body).not_to include("<html")
    end

    it "answers a form submission with the created proposal" do
      expect do
        post "/api/proposals",
             headers: user_headers.merge("Accept" => "text/html"),
             params: { proposal: valid_proposal_params }
      end.to change(Proposal, :count).by(1)

      expect(response).to have_http_status(:created)
      expect(response.media_type).to eq "application/json"
      expect(Proposal.find(response.parsed_body["id"]).title).to eq "A great idea"
    end

    it "does not render HTML for a missing proposal" do
      get "/api/proposals/0", headers: token_headers, as: :json

      expect(response).to have_http_status(:not_found)
      expect(response.media_type).to eq "application/json"
      expect(response.body).not_to include("<html")
      assert_openapi_conform(status: 404)
    end

    it "does not start a session" do
      get "/api/proposals", headers: token_headers, as: :json

      expect(response).to have_http_status(:ok)
      expect(Array(response.headers["Set-Cookie"]).join).not_to include("_consul_session")
    end

    it "still starts a session on the website" do
      get proposals_path

      expect(Array(response.headers["Set-Cookie"]).join).to include("_consul_session")
    end

    it "accepts a bearer token when HTTP basic is enabled" do
      enable_http_basic

      get "/api/proposals", headers: token_headers, as: :json

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq "application/json"
      expect(response.headers["WWW-Authenticate"].to_s).not_to include("Basic")
    end

    it "does not answer the API with the HTTP basic challenge" do
      enable_http_basic

      get "/api/proposals", as: :json

      expect(response).to have_http_status(:unauthorized)
      expect(response.media_type).to eq "application/json"
      expect(response.body).not_to include("HTTP Basic")
      expect(response.headers["WWW-Authenticate"].to_s).not_to include("Basic")
    end

    it "still requires HTTP basic on the website" do
      enable_http_basic

      get proposals_path

      expect(response).to have_http_status(:unauthorized)
      expect(response.headers["WWW-Authenticate"]).to include("Basic")
    end

    it "does not accept an API bearer token as HTTP basic on the website" do
      enable_http_basic

      get proposals_path, headers: token_headers

      expect(response).to have_http_status(:unauthorized)
      expect(response.headers["WWW-Authenticate"]).to include("Basic")
    end

    it "allows the website with the HTTP basic credentials" do
      enable_http_basic
      credentials = ActionController::HttpAuthentication::Basic.encode_credentials(
        "staging",
        "staging-secret"
      )

      get proposals_path, headers: { "Authorization" => credentials }

      expect(response).to have_http_status(:ok)
    end
  end

  describe "GET index" do
    it "creates the identified user" do
      get "/api/proposals", headers: user_headers("external-citizen-99"), as: :json

      user = User.find_by!(api_client: client, external_api_user_id: "external-citizen-99")
      expect(response).to have_http_status(:ok)
      expect(user.username).to be_present
      expect(user.username).not_to include("external-citizen-99")
      expect(user.email).to be(nil)
      expect(user.erased?).to be false
    end

    it "persists verification on a read" do
      get "/api/proposals",
          headers: user_headers("12345", "X-Client-User-Verified" => "true"),
          as: :json

      user = User.find_by!(api_client: client, external_api_user_id: "12345")

      expect(response).to have_http_status(:ok)
      expect(user.verified_at).to be_present
    end

    it "lists all proposals" do
      titles = ["API for me!", "API for you!", "API for everyone!"]
      titles.each { |title| create(:proposal, title: title) }

      get "/api/proposals", headers: token_headers, as: :json

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.count).to eq 3
      expect(response.parsed_body.map { it[:title] }).to match_array titles
      assert_openapi_conform(status: 200)
    end

    it "includes proposals featured on the website" do
      Setting["feature.featured_proposals"] = true
      Setting["featured_proposals_number"] = 3
      create(:proposal, title: "Featured catalogue title")
      create(:proposal, title: "Ordinary catalogue title")

      get "/api/proposals", headers: token_headers, as: :json

      expect(response.parsed_body.map { it[:title] }).to match_array [
        "Featured catalogue title",
        "Ordinary catalogue title"
      ]
    end

    it "orders featured proposals with the rest of the catalogue" do
      Setting["feature.featured_proposals"] = true
      Setting["featured_proposals_number"] = 1
      first = create(:proposal, title: "First by hot score title")
      featured = create(:proposal, title: "Featured by confidence title")
      first.update_columns(hot_score: 50, confidence_score: 1, cached_votes_up: 1)
      featured.update_columns(hot_score: 1, confidence_score: 100, cached_votes_up: 10)

      get "/api/proposals", headers: token_headers, as: :json

      expect(response.parsed_body.map { it[:title] }).to eq [
        "First by hot score title",
        "Featured by confidence title"
      ]

      get "/api/proposals", params: { order: "confidence_score" }, headers: token_headers

      expect(response.parsed_body.map { it[:title] }).to eq [
        "Featured by confidence title",
        "First by hot score title"
      ]
      assert_openapi_conform(status: 200)
    end

    it "paginates featured proposals in their catalogue position" do
      Setting["feature.featured_proposals"] = true
      Setting["featured_proposals_number"] = 1
      per_page = 2
      allow(Proposal).to receive(:default_per_page).and_return(per_page)
      featured = create(:proposal, title: "Featured by confidence title")
      middle = create(:proposal, title: "Middle by hot score title")
      first = create(:proposal, title: "First by hot score title")
      featured.update_columns(hot_score: 1, confidence_score: 100, cached_votes_up: 10)
      middle.update_columns(hot_score: 10, confidence_score: 1, cached_votes_up: 0)
      first.update_columns(hot_score: 50, confidence_score: 1, cached_votes_up: 0)

      get "/api/proposals", headers: token_headers, as: :json

      expect(response.parsed_body.map { it[:title] }).to eq [
        "First by hot score title",
        "Middle by hot score title"
      ]

      get "/api/proposals", params: { page: 2 }, headers: token_headers

      expect(response.parsed_body.map { it[:title] }).to eq ["Featured by confidence title"]
      assert_openapi_conform(status: 200)
    end

    it "includes a selected proposal featured on the website" do
      Setting["feature.featured_proposals"] = true
      Setting["featured_proposals_number"] = 1
      create(:proposal, :selected, title: "Selected catalogue title")

      get "/api/proposals", params: { selected: "1" }, headers: token_headers

      expect(response.parsed_body.map { it[:title] }).to eq ["Selected catalogue title"]
      assert_openapi_conform(status: 200)
    end
  end

  describe "GET show" do
    it "shows proposals" do
      proposal = create(:proposal)

      get "/api/proposals/#{proposal.id}", headers: token_headers, as: :json

      expect(response).to have_http_status(:ok)
      assert_openapi_conform(status: 200)
      expect(response.parsed_body["id"]).to be_present
      expect(response.parsed_body["title"]).to be_present
    end
  end

  describe "locale" do
    it "translates a proposal without storing the locale" do
      proposal = create(:proposal, title: "English title", summary: "English summary")
      I18n.with_locale(:es) do
        proposal.update!(title: "Título en español", summary: "Resumen en español")
      end
      user = client.find_or_create_user!("12345")
      user.update!(locale: "fr")

      get "/api/proposals/#{proposal.id}?locale=es", headers: user_headers, as: :json

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body["title"]).to eq "Título en español"
      expect(user.reload.locale).to eq "fr"

      get "/api/proposals/#{proposal.id}", headers: user_headers, as: :json

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body["title"]).to eq "English title"
      expect(user.reload.locale).to eq "fr"
    end

    it "does not store the locale when supporting a proposal" do
      proposal = create(:proposal)
      user = client.find_or_create_user!("12345")
      user.update!(locale: "fr")

      post "/api/proposals/#{proposal.id}/vote?locale=es",
           headers: user_headers("12345", "X-Client-User-Verified" => "true"), as: :json

      expect(response).to have_http_status(:created)
      expect(proposal.reload.votes_for.count).to eq 1
      expect(user.reload.locale).to eq "fr"
      expect(user.verified_at).to be_present
    end
  end

  describe "read-only clients" do
    let(:client) { create(:api_client, scope: Api::Client::SCOPE_READ_ONLY) }

    it "forbids creating proposals" do
      post "/api/proposals", headers: user_headers, params: { proposal: valid_proposal_params }, as: :json

      expect(response).to have_http_status(:forbidden)
      assert_openapi_conform(status: 403)
    end

    it "forbids voting" do
      proposal = create(:proposal)

      post "/api/proposals/#{proposal.id}/vote", headers: user_headers, as: :json

      expect(response).to have_http_status(:forbidden)
    end

    it "does not create users" do
      get "/api/proposals", headers: user_headers, as: :json

      expect(User.where(api_client: client)).to be_empty
    end
  end

  describe "clients without verification rights" do
    let(:client) { create(:api_client, scope: Api::Client::SCOPE_READ_WRITE) }

    describe "POST create" do
      it "creates valid proposals" do
        post "/api/proposals", headers: user_headers, params: { proposal: valid_proposal_params }, as: :json

        expect(response).to have_http_status(:created)
        expect(response.parsed_body["id"]).to be_present
        expect(response.parsed_body["title"]).to eq "A great idea"
        assert_openapi_conform(status: 201)
      end

      it "lazily creates an active user without email" do
        post "/api/proposals", headers: user_headers("external-citizen-99"),
                               params: { proposal: valid_proposal_params }, as: :json

        user = User.find_by(api_client: client, external_api_user_id: "external-citizen-99")
        expect(user).to be_present
        expect(user.username).to be_present
        expect(user.username).not_to include("external-citizen-99")
        expect(user.email).to be(nil)
        expect(user.document_number).to be(nil)
        expect(user.erased?).to be false
        expect(user.verified_at).to be(nil)
        expect(User.active).to include(user)
      end

      it "shows the author username on the website" do
        post "/api/proposals", headers: user_headers("external-citizen-99"),
                               params: { proposal: valid_proposal_params }, as: :json

        proposal = Proposal.find(response.parsed_body["id"])

        get proposal_path(proposal)

        expect(response).to have_http_status(:ok)
        expect(response.body).to include(proposal.author.username)
        expect(response.body).not_to include("external-citizen-99")
      end

      it "rejects an erased external user" do
        client.find_or_create_user!("12345").erase

        expect do
          post "/api/proposals", headers: user_headers, params: { proposal: valid_proposal_params }, as: :json
        end.not_to change(Proposal, :count)

        expect(response).to have_http_status(:forbidden)
        expect(User.where(api_client: client, external_api_user_id: "12345").count).to eq 1
      end

      it "rejects a blocked external user" do
        client.find_or_create_user!("12345").block

        expect do
          post "/api/proposals", headers: user_headers, params: { proposal: valid_proposal_params }, as: :json
        end.not_to change(Proposal, :count)

        expect(response).to have_http_status(:forbidden)
        expect(User.with_hidden.where(api_client: client, external_api_user_id: "12345").count).to eq 1
      end

      it "reuses the user for the same external id" do
        2.times do
          post "/api/proposals", headers: user_headers, params: { proposal: valid_proposal_params }, as: :json
        end

        expect(User.where(api_client: client).count).to eq 1
      end

      it "creates a distinct user for each external id" do
        post "/api/proposals", headers: user_headers("citizen-1"),
                               params: { proposal: valid_proposal_params }, as: :json
        post "/api/proposals", headers: user_headers("citizen-2"),
                               params: { proposal: valid_proposal_params }, as: :json

        usernames = User.where(api_client: client).pluck(:username)
        expect(usernames.size).to eq 2
        expect(usernames.uniq.size).to eq 2
      end

      it "rejects invalid proposals" do
        post "/api/proposals", headers: user_headers, params: { proposal: { title: "" }}, as: :json

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.parsed_body["errors"]["title"]).to include "can't be blank"
      end

      it "rejects invalid nested translations using the attribute names" do
        post "/api/proposals", headers: user_headers, params: {
          proposal: {
            translations_attributes: {
              "0" => { locale: "en", title: "", summary: "" }
            },
            responsible_name: "John Snow",
            terms_of_service: "1"
          }
        }, as: :json

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.parsed_body["errors"].keys).to include("translations.title", "translations.summary")
        expect(response.parsed_body["errors"]["translations.title"]).to include "can't be blank"
        expect(response.parsed_body["errors"]["translations.summary"]).to include "can't be blank"
      end

      it "requires the X-Client-User header" do
        post "/api/proposals", headers: token_headers, params: { proposal: valid_proposal_params }, as: :json

        expect(response).to have_http_status(:unauthorized)
        expect(response.parsed_body["error"]).to include "X-Client-User"
      end

      it "reuses the user across tokens of the same client" do
        post "/api/proposals", headers: user_headers, params: { proposal: valid_proposal_params }, as: :json
        proposal = Proposal.find(response.parsed_body["id"])
        other_token = create(:api_token, client: client)

        patch "/api/proposals/#{proposal.id}",
              headers: user_headers.merge("Authorization" => "Bearer #{other_token.plain_token}"),
              params: { proposal: { title: "Updated by the other token" }}, as: :json

        expect(response).to have_http_status(:ok)
        expect(User.where(api_client: client).count).to eq 1
        expect(proposal.reload.author.external_api_user_id).to eq "12345"
      end

      it "keeps the same external id separate for each client" do
        post "/api/proposals", headers: user_headers("shared"),
                               params: { proposal: valid_proposal_params }, as: :json
        proposal = Proposal.find(response.parsed_body["id"])
        other_client = create(:api_client, scope: Api::Client::SCOPE_READ_WRITE)
        other_token = create(:api_token, client: other_client)

        patch "/api/proposals/#{proposal.id}",
              headers: {
                "Authorization" => "Bearer #{other_token.plain_token}",
                "X-Client-User" => "shared"
              },
              params: { proposal: { title: "Taken over" }}, as: :json

        expect(response).to have_http_status(:forbidden)
        expect(User.where(external_api_user_id: "shared").pluck(:api_client_id))
          .to contain_exactly(client.id, other_client.id)
        expect(proposal.reload.title).not_to eq "Taken over"
      end

      it "does not take over an existing web account" do
        web_user = create(:user, email: "citizen@consul.dev", username: "citizen", phone_number: "600111222")

        post "/api/proposals", headers: user_headers("citizen@consul.dev"),
                               params: { proposal: valid_proposal_params }, as: :json

        api_user = User.find_by!(api_client: client, external_api_user_id: "citizen@consul.dev")
        expect(api_user).not_to eq web_user
        expect(web_user.reload.api_client_id).to be(nil)
        expect(web_user.email).to eq "citizen@consul.dev"
        expect(web_user.phone_number).to eq "600111222"
      end
    end

    describe "POST vote" do
      let(:proposal) { create(:proposal) }

      it "forbids voting" do
        post "/api/proposals/#{proposal.id}/vote", headers: user_headers, as: :json

        expect(response).to have_http_status(:forbidden)
      end

      it "ignores the verification assertion" do
        post "/api/proposals/#{proposal.id}/vote",
             headers: user_headers("12345", "X-Client-User-Verified" => "true"), as: :json

        expect(response).to have_http_status(:forbidden)
        user = User.find_by(api_client: client, external_api_user_id: "12345")
        expect(user.verified_at).to be(nil)
      end

      it "allows voting when the user is already verified" do
        client.find_or_create_user!("12345").update!(verified_at: Time.current)

        post "/api/proposals/#{proposal.id}/vote", headers: user_headers, as: :json

        expect(response).to have_http_status(:created)
        expect(proposal.reload.cached_votes_up).to eq 1
        expect(User.find_by!(external_api_user_id: "12345").verified_at).to be_present
      end

      it "allows voting when the site skips verification without storing it" do
        Setting["feature.user.skip_verification"] = "true"

        post "/api/proposals/#{proposal.id}/vote", headers: user_headers, as: :json

        expect(response).to have_http_status(:created)
        expect(proposal.reload.cached_votes_up).to eq 1
        expect(User.find_by!(api_client: client, external_api_user_id: "12345").verified_at).to be(nil)
      end
    end
  end

  describe "fully trusted clients" do
    describe "POST vote" do
      let(:proposal) { create(:proposal) }

      it "forbids voting without the verification assertion" do
        post "/api/proposals/#{proposal.id}/vote", headers: user_headers, as: :json

        expect(response).to have_http_status(:forbidden)
      end

      it "verifies the user and registers the vote" do
        post "/api/proposals/#{proposal.id}/vote",
             headers: user_headers("12345", "X-Client-User-Verified" => "true"), as: :json

        expect(response).to have_http_status(:created)
        expect(response.parsed_body["cached_votes_up"]).to eq 1
        assert_openapi_conform(status: 201)
        user = User.find_by(api_client: client, external_api_user_id: "12345")
        expect(user.verified_at).to be_present
        expect(user.level_three_verified?).to be true
        expect(user.level_two_or_three_verified?).to be true
        expect(user.email).to be(nil)
        expect(user.erased?).to be false
        expect(proposal.reload.voters).to include(user)
        expect(Follow.where(user: user, followable: proposal).count).to eq 1
      end

      it "keeps the verification when the client scope is reduced" do
        post "/api/proposals/#{proposal.id}/vote",
             headers: user_headers("12345", "X-Client-User-Verified" => "true"), as: :json

        user = User.find_by!(api_client: client, external_api_user_id: "12345")
        verified_at = user.verified_at
        client.update!(scope: Api::Client::SCOPE_READ_WRITE)

        get "/api/proposals", headers: user_headers, as: :json

        expect(response).to have_http_status(:ok)
        expect(user.reload.verified_at).to eq verified_at
        expect(user.level_three_verified?).to be true
      end

      it "keeps the user verified on subsequent requests" do
        post "/api/proposals/#{proposal.id}/vote",
             headers: user_headers("12345", "X-Client-User-Verified" => "true"), as: :json

        post "/api/proposals/#{proposal.id}/vote", headers: user_headers, as: :json

        expect(response).to have_http_status(:created)
        expect(proposal.reload.cached_votes_up).to eq 1
      end

      it "does not support a draft" do
        draft = create(:proposal, :draft)

        post "/api/proposals/#{draft.id}/vote",
             headers: user_headers("12345", "X-Client-User-Verified" => "true"), as: :json

        user = User.find_by!(api_client: client, external_api_user_id: "12345")

        expect(response).to have_http_status(:forbidden)
        expect(draft.reload.votes_for.count).to eq 0
        expect(Follow.where(followable: draft)).to be_empty
        expect(user.verified_at).to be_present
      end

      it "does not support an archived proposal" do
        archived = create(:proposal, :archived)

        post "/api/proposals/#{archived.id}/vote",
             headers: user_headers("12345", "X-Client-User-Verified" => "true"), as: :json

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.parsed_body["errors"]["base"]).to eq [
          "This proposal has been archived and can't collect supports."
        ]
        assert_openapi_conform(status: 422)
        expect(archived.reload.votes_for.count).to eq 0
        expect(archived.cached_votes_up).to eq 0
        expect(Follow.where(followable: archived)).to be_empty
      end
    end
  end

  describe "PATCH update" do
    let(:author) { client.find_or_create_user!("12345") }
    let(:proposal) { create(:proposal, author: author, title: "Original title") }

    it "updates a valid proposal" do
      patch "/api/proposals/#{proposal.id}", headers: user_headers,
                                             params: { proposal: { title: "Update!" }}, as: :json

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body["title"]).to eq "Update!"
      assert_openapi_conform(status: 200)
    end

    it "adds a new translation when using a different locale" do
      patch "/api/proposals/#{proposal.id}?locale=es", headers: user_headers, params: {
        proposal: {
          title: "Nuevo texto",
          summary: "En otro idioma",
          description: "Y con correcciones de algunos fallos"
        }
      }, as: :json

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body["title"]).to eq "Nuevo texto"
      expect(proposal.reload.translations.pluck(:locale, :title).to_h).to eq(
        { "en" => "Original title", "es" => "Nuevo texto" }
      )
    end

    it "does not update an invalid proposal" do
      original_title = proposal.title

      patch "/api/proposals/#{proposal.id}", headers: user_headers,
                                             params: { proposal: { title: "", summary: "" }}, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body["errors"].keys).to eq ["title", "summary"]
      expect(response.parsed_body["errors"]["title"]).to include "can't be blank"
      expect(proposal.reload.title).to eq original_title
    end

    it "does not delete the only translation" do
      patch "/api/proposals/#{proposal.id}", headers: user_headers, params: {
        proposal: {
          translations_attributes: {
            "0" => { id: proposal.translations.first.id, _destroy: "1" }
          }
        }
      }, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body["errors"]["base"]).to eq [
        "It's mandatory to provide at least one translation"
      ]
      expect(proposal.reload.translations).to be_present
    end

    it "forbids access to other users" do
      proposal.update!(author: client.find_or_create_user!("999"))

      patch "/api/proposals/#{proposal.id}", headers: user_headers,
                                             params: { proposal: { title: "Update!" }}, as: :json

      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body["error"]).to include "You do not have permission"
      assert_openapi_conform(status: 403)
    end
  end

  describe "PATCH retire" do
    let(:author) { client.find_or_create_user!("12345") }
    let(:proposal) { create(:proposal, author: author) }

    it "retires a proposal with an explanation" do
      patch "/api/proposals/#{proposal.id}/retire", headers: user_headers, params: {
        proposal: { retired_reason: "duplicated", retired_explanation: "Submitted twice." }
      }, as: :json

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body["retired_explanation"]).to eq "Submitted twice."
      assert_openapi_conform(status: 200)
    end

    it "does not retire a proposal without a reason" do
      patch "/api/proposals/#{proposal.id}/retire", headers: user_headers, params: {
        proposal: { retired_explanation: "Submitted twice." }
      }, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body["errors"]).to be_present
      assert_openapi_conform(status: 422)
    end

    it "forbids access to other users" do
      proposal.update!(author: client.find_or_create_user!("999"))

      patch "/api/proposals/#{proposal.id}/retire", headers: user_headers, params: {
        proposal: { retired_reason: "duplicated", retired_explanation: "Submitted twice." }
      }, as: :json

      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body["error"]).to include "You do not have permission"
    end
  end

  describe "PATCH publish" do
    let(:author) { client.find_or_create_user!("12345") }
    let(:proposal) { create(:proposal, :draft, author: author) }

    it "publishes a proposal" do
      patch "/api/proposals/#{proposal.id}/publish", headers: user_headers, as: :json

      expect(response).to have_http_status(:ok)
      assert_openapi_conform(status: 200)
    end

    it "forbids access to other users" do
      proposal.update!(author: client.find_or_create_user!("999"))

      patch "/api/proposals/#{proposal.id}/publish", headers: user_headers, as: :json

      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body["error"]).to include "You do not have permission"
    end
  end
end
