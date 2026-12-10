class AddApiClientToUsers < ActiveRecord::Migration[8.0]
  def change
    add_reference :users, :api_client, foreign_key: { to_table: :api_clients }
    add_column :users, :external_api_user_id, :string
    add_index :users, %i[api_client_id external_api_user_id],
              unique: true, where: "api_client_id IS NOT NULL"
  end
end
