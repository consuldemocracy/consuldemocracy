class Api::Token < ApplicationRecord
  belongs_to :client

  validates :token_digest, presence: true, uniqueness: true

  attr_reader :plain_token

  before_validation :generate_token, on: :create

  scope :active, -> { where(revoked_at: nil).not_expired }
  scope :not_expired, -> { where(expires_at: nil).or(where(expires_at: Time.current..)) }

  def self.find_active_by_token(plain_token)
    return if plain_token.blank?

    active.find_by(token_digest: digest(plain_token))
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
