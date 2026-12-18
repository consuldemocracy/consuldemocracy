require "rails_helper"

describe Api::Client do
  let(:client) { create(:api_client) }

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

  describe "#writable?" do
    it "is false for clients with no access level" do
      expect(Api::Client.new(access_level: nil)).not_to be_writable
    end

    it "is false for read-only clients" do
      expect(Api::Client.new(access_level: :read_only)).not_to be_writable
    end

    it "is true for read-write clients" do
      expect(Api::Client.new(access_level: :read_write)).to be_writable
    end

    it "is true for read-write-verified clients" do
      expect(Api::Client.new(access_level: :read_write_verified)).to be_writable
    end
  end

  describe "#find_or_create_user!" do
    it "creates an active user with a public username and no contact details" do
      user = client.find_or_create_user!("citizen-1")

      expect(user.erased_at).to be(nil)
      expect(user.email).to be(nil)
      expect(user.username).to be_present
      expect(user.username).not_to include("citizen-1")
      expect(user.username.length).to be <= User.username_max_length
      expect(user.document_number).to be(nil)
      expect(user.phone_number).to be(nil)
      expect(user).to be_valid
      expect(User.active).to include(user)
    end

    it "returns a hidden user instead of inserting a duplicate" do
      user = client.find_or_create_user!("hidden-citizen")
      user.hide

      expect(client.find_or_create_user!("hidden-citizen")).to eq user
      expect(Api::ExternalIdentity.where(client: client, external_id: "hidden-citizen").count).to eq 1
    end

    it "returns the same user for the same external id" do
      first = client.find_or_create_user!("citizen-1")
      second = client.find_or_create_user!("citizen-1")

      expect(second).to eq first
      expect(second.username).to eq first.username
      expect(client.users.count).to eq 1
    end

    it "gives different usernames to different citizens" do
      first = client.find_or_create_user!("citizen-1")
      second = client.find_or_create_user!("citizen-2")

      expect(second).not_to eq first
      expect(first.username).not_to eq second.username
      expect(first.username).not_to include("citizen-1")
      expect(second.username).not_to include("citizen-2")
    end

    it "does not mix the same external id across clients" do
      other_client = create(:api_client)
      first = client.find_or_create_user!("shared")
      second = other_client.find_or_create_user!("shared")

      expect(second).not_to eq first
      expect(Api::ExternalIdentity.where(external_id: "shared").count).to eq 2
    end

    it "does not reuse a web user with the same email, username or phone" do
      web_user = create(:user, email: "citizen@consul.dev", username: "citizen", phone_number: "600111222")

      api_user = client.find_or_create_user!("citizen@consul.dev")

      expect(api_user).not_to eq web_user
      expect(web_user.reload.api_clients).to be_empty
      expect(web_user.phone_number).to eq "600111222"
    end

    it "keeps the surrounding transaction usable after a unique index conflict", :race_condition do
      client
      ready = Queue.new
      resume = Queue.new
      waiting = true
      callback = lambda do |user|
        next unless user.external_identities.any? { |link| link.external_id == "same-citizen" } && waiting

        waiting = false
        ready << true
        resume.pop
      end
      User.set_callback(:validation, :after, callback)

      error = nil
      thread = Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          User.transaction do
            client.find_or_create_user!("same-citizen")
            User.create!(
              username: "after-index-race",
              email: "after-index-race@consul.dev",
              password: User.random_password,
              terms_of_service: "1"
            )
          end
        end
      rescue StandardError => e
        error = e
      end

      ready.pop
      client.find_or_create_user!("same-citizen")
      resume << true
      thread.join

      expect(error).to be(nil)
      expect(Api::ExternalIdentity.where(client: client, external_id: "same-citizen").count).to eq 1
      expect(User.find_by(username: "after-index-race")).to be_present
    ensure
      User.skip_callback(:validation, :after, callback)
      if thread&.alive?
        resume << true
        thread.join
      end
    end

    it "does not create two users when four requests overlap", :race_condition do
      client
      errors = []
      mutex = Mutex.new

      with_sleep_after_validations(User) do
        4.times.map do
          Thread.new do
            ActiveRecord::Base.connection_pool.with_connection do
              client.find_or_create_user!("same-citizen")
            end
          rescue StandardError => e
            mutex.synchronize { errors << e }
          end
        end.each(&:join)
      end

      expect(errors).to be_empty
      created = Api::ExternalIdentity.where(client: client, external_id: "same-citizen")
      expect(created.count).to eq 1
      expect(created.take.user.erased_at).to be(nil)
    end

    it "returns the user when four requests lose the unique index conflict", :race_condition do
      client
      waiting = Queue.new
      release = Queue.new
      callback = lambda do |user|
        has_external_id = user.external_identities.any? { |link| link.external_id == "same-citizen" }
        next unless has_external_id && !user.persisted?
        next if Thread.current == Thread.main

        waiting << true
        release.pop
      end
      User.set_callback(:validation, :before, callback)

      errors = Queue.new
      threads = 4.times.map do
        Thread.new do
          ActiveRecord::Base.connection_pool.with_connection do
            client.find_or_create_user!("same-citizen")
          end
        rescue StandardError => e
          errors << e
        end
      end

      4.times { waiting.pop }
      client.find_or_create_user!("same-citizen")
      4.times { release << true }
      threads.each(&:join)

      expect(errors.size).to eq 0
      expect(Api::ExternalIdentity.where(client: client, external_id: "same-citizen").count).to eq 1
    ensure
      User.skip_callback(:validation, :before, callback)
      if threads
        4.times { release << true }
        threads.each(&:join)
      end
    end

    it "raises when the new user is invalid for another reason" do
      allow(User).to receive(:random_password).and_return("a")

      expect { client.find_or_create_user!("citizen-1") }
        .to raise_error(ActiveRecord::RecordInvalid) do |invalid|
          expect(invalid.record.errors.attribute_names).to include(:password)
        end
      expect(Api::ExternalIdentity.where(external_id: "citizen-1")).to be_empty
    end

    it "raises when the generated username is taken" do
      create(:user, username: "TakenName")
      allow(User).to receive(:random_username).and_return("TakenName")

      expect { client.find_or_create_user!("citizen-1") }
        .to raise_error(ActiveRecord::RecordInvalid) do |invalid|
          expect(invalid.record.errors.attribute_names).to eq [:username]
        end
      expect(Api::ExternalIdentity.where(external_id: "citizen-1")).to be_empty
    end
  end

  describe "destroy" do
    it "does not unlink external users" do
      user = client.find_or_create_user!("citizen-1")
      token = create(:api_token, client: client)

      expect(client.destroy).to be false
      expect(user.reload.api_clients).to contain_exactly(client)
      expect(client.find_or_create_user!("citizen-1")).to eq user
      expect(Api::Token.exists?(token.id)).to be true
    end

    it "does not unlink a hidden external user" do
      user = client.find_or_create_user!("citizen-1")
      user.hide

      expect(client.destroy).to be false
      expect(user.reload.api_clients).to contain_exactly(client)
    end

    it "deletes a client that has no external users" do
      token = create(:api_token, client: client)

      expect(client.destroy).to be_truthy
      expect(Api::Client.where(id: client.id)).to be_empty
      expect(Api::Token.where(id: token.id)).to be_empty
    end
  end
end
