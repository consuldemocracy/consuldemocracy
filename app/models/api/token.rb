class Api::Token < ApplicationRecord
  belongs_to :client,
             class_name: "Api::Client",
             foreign_key: :api_client_id,
             inverse_of: :tokens

  validates :token_digest, presence: true, uniqueness: true

  attr_reader :plain_token

  before_validation :generate_token, on: :create

  def active?
    revoked_at.nil? && (expires_at.nil? || expires_at > Time.current)
  end

  def self.find_active_by_token(plain_token)
    return if plain_token.blank?

    token = find_by(token_digest: digest(plain_token))
    token if token&.active?
  end

  def self.digest(plain_token)
    Digest::SHA256.hexdigest(plain_token)
  end

  private

    def generate_token
      @plain_token ||= SecureRandom.base58(32)
      self.token_digest = self.class.digest(plain_token)
    end
end
