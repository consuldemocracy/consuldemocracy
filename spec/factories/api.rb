FactoryBot.define do
  factory :api_client, class: "Api::Client" do
    name  { "Integration" }
    scope { Api::Client::SCOPE_READ_WRITE_VERIFIED }
  end

  factory :api_token, class: "Api::Token" do
    client { association :api_client }
  end
end
