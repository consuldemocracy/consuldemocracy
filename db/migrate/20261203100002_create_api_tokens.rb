class CreateApiTokens < ActiveRecord::Migration[8.0]
  def change
    create_table :api_tokens do |t|
      t.references :api_client, null: false, foreign_key: { to_table: :api_clients }
      t.string :name
      t.string :token_digest, null: false
      t.datetime :expires_at
      t.datetime :revoked_at

      t.timestamps
    end
    add_index :api_tokens, :token_digest, unique: true
  end
end
