FactoryBot.define do
  factory :api_client, class: "Api::Client" do
    name  { "Integration" }
    access_level { :read_write_verified }
  end

  factory :api_token, class: "Api::Token" do
    client { association :api_client }
  end
end
