require "rails_helper"

describe Api::Client do
  describe "validations" do
    it "is valid" do
      expect(build(:api_client)).to be_valid
    end

    it "is not valid without a name" do
      expect(build(:api_client, name: nil)).not_to be_valid
    end

    it "is not valid without an access level" do
      expect(build(:api_client, access_level: nil)).not_to be_valid
    end
  end

  describe "associations" do
    it "destroys dependent tokens" do
      client = create(:api_client)
      2.times { create(:api_token, client: client) }
      token_from_another_client = create(:api_token, client: create(:api_client))

      expect { client.destroy }.to change(Api::Token, :count).by(-2)
      expect(Api::Token.all).to match_array [token_from_another_client]
    end
  end
end
