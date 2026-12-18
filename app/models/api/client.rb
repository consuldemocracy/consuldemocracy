class Api::Client < ApplicationRecord
  enum :access_level, {
    read_only: "read_only",
    read_write: "read_write",
    read_write_verified: "read_write_verified"
  }

  has_many :tokens, dependent: :destroy
  has_many :external_identities, dependent: :restrict_with_error
  has_many :users, -> { with_hidden }, through: :external_identities

  validates :name, :access_level, presence: true

  def writable?
    read_write? || read_write_verified?
  end

  def find_or_create_user!(external_id)
    external_identities.find_by(external_id: external_id)&.user ||
      create_user!(external_id)
  end

  private

    def create_user!(external_id)
      user = User.new(
        email: nil,
        username: User.random_username,
        password: User.random_password,
        terms_of_service: "1"
      )
      user.external_identities.build(client: self, external_id: external_id)
      ActiveRecord::Base.transaction(requires_new: true) do
        user.save!
      end
      user
    rescue ActiveRecord::RecordNotUnique
      external_identities.find_by!(external_id: external_id).user
    end
end
