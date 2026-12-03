require "rails_helper"

describe Api::Token do
  describe "token digest generation" do
    let(:token) { create(:api_token) }

    it "generates the token and stores only its digest" do
      expect(token.plain_token.length).to eq 32
      expect(token.token_digest).to eq Api::Token.digest(token.plain_token)
      expect(token.token_digest).not_to eq token.plain_token
    end

    it "does not regenerate the token on update" do
      digest = token.token_digest

      token.update!(name: "Updated name")

      expect(token.token_digest).to eq digest
    end

    it "doesn't store the plain token in the database" do
      expect(Api::Token.find(token.id).plain_token).to be nil
    end
  end

  describe "validations" do
    it "is valid" do
      expect(build(:api_token)).to be_valid
    end

    it "is not valid with a duplicate token" do
      token = create(:api_token)
      allow(SecureRandom).to receive(:base58).and_return(token.plain_token)

      expect(build(:api_token)).not_to be_valid
    end
  end

  describe ".find_active_by_token" do
    it "finds tokens given a plain token" do
      token = create(:api_token)

      expect(Api::Token.find_active_by_token(token.plain_token)).to eq token
    end

    it "does not find revoked or expired tokens" do
      revoked = create(:api_token, revoked_at: Time.current)
      expired = create(:api_token, expires_at: 1.hour.ago)

      expect(Api::Token.find_active_by_token(revoked.plain_token)).to be nil
      expect(Api::Token.find_active_by_token(expired.plain_token)).to be nil
    end

    it "returns nil given nil" do
      expect(Api::Token.find_active_by_token(nil)).to be nil
    end

    it "returns nil given an empty string" do
      token = create(:api_token)
      token.update_column(:token_digest, Api::Token.digest(""))

      expect(Api::Token.find_active_by_token("")).to be nil
    end
  end

  describe ".active" do
    it "returns tokens that are not revoked and have no expiry or a future one" do
      no_expiry = create(:api_token)
      future_expiry = create(:api_token, expires_at: 1.hour.from_now)

      expect(Api::Token.active).to match_array [no_expiry, future_expiry]
    end

    it "does not return revoked or expired tokens" do
      create(:api_token, revoked_at: Time.current)
      create(:api_token, expires_at: 1.hour.ago)

      expect(Api::Token.active).to be_empty
    end
  end
end
