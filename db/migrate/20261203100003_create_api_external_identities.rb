class CreateApiExternalIdentities < ActiveRecord::Migration[8.0]
  def change
    create_table :api_external_identities do |t|
      t.references :client, null: false, foreign_key: { to_table: :api_clients }
      t.references :user, null: false, foreign_key: true
      t.string :external_id, null: false

      t.timestamps
    end

    add_index :api_external_identities, %i[client_id external_id], unique: true
  end
end
