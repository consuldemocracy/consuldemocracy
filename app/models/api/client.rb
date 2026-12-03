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
end
