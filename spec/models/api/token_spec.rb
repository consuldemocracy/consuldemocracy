require "rails_helper"

describe Api::Token do
  let(:client) { create(:api_client) }

  it "generates the token and stores only its digest" do
    token = create(:api_token, client: client)

    expect(token.plain_token.length).to eq 32
    expect(token.token_digest).to eq Api::Token.digest(token.plain_token)
    expect(token.token_digest).not_to eq token.plain_token
    expect(Api::Token.find_active_by_token(token.plain_token)).to eq token
  end

  it "does not find revoked or expired tokens" do
    revoked = create(:api_token, client: client, revoked_at: Time.current)
    expired = create(:api_token, client: client, expires_at: 1.hour.ago)

    expect(Api::Token.find_active_by_token(revoked.plain_token)).to be(nil)
    expect(Api::Token.find_active_by_token(expired.plain_token)).to be(nil)
  end

  it "does not find a token stored in another tenant schema" do
    plain_token = create(:api_token, client: client).plain_token
    tenant = create(:tenant)

    Tenant.switch(tenant.schema) do
      expect(Api::Token.find_active_by_token(plain_token)).to be(nil)
    end
  end
end
