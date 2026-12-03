class Api::Client < ApplicationRecord
  enum :access_level, {
    read_only: "read_only",
    read_write: "read_write",
    read_write_verified: "read_write_verified"
  }

  has_many :tokens, dependent: :destroy

  validates :name, :access_level, presence: true
end
