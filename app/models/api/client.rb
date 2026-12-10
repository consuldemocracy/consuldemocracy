class Api::Client < ApplicationRecord
  SCOPE_READ_ONLY = "read_only".freeze
  SCOPE_READ_WRITE = "read_write".freeze
  SCOPE_READ_WRITE_VERIFIED = "read_write_verified".freeze

  SCOPES = [SCOPE_READ_ONLY, SCOPE_READ_WRITE, SCOPE_READ_WRITE_VERIFIED].freeze

  has_many :tokens,
           class_name: "Api::Token",
           foreign_key: :api_client_id,
           inverse_of: :client,
           dependent: :destroy
  has_many :users, -> { with_hidden }, inverse_of: :api_client, dependent: :restrict_with_error

  validates :name, presence: true
  validates :scope, inclusion: { in: SCOPES }

  def read_only?
    scope == SCOPE_READ_ONLY
  end

  def read_write?
    scope == SCOPE_READ_WRITE
  end

  def read_write_verified?
    scope == SCOPE_READ_WRITE_VERIFIED
  end

  def writable?
    !read_only?
  end

  def find_or_create_user!(external_user_id)
    users.find_by(external_api_user_id: external_user_id) ||
      users.create_or_find_by!(external_api_user_id: external_user_id) do |user|
        user.email = nil
        user.username = User.random_username
        user.password = User.random_password
        user.terms_of_service = "1"
      end
  rescue ActiveRecord::RecordInvalid => e
    raise unless e.record.errors.of_kind?(:external_api_user_id, :taken)

    users.find_by!(external_api_user_id: external_user_id)
  end
end
