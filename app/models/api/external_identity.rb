class Api::ExternalIdentity < ApplicationRecord
  belongs_to :client
  belongs_to :user, -> { with_hidden }, inverse_of: :external_identities
end
