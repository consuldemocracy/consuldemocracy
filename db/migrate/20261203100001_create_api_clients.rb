class CreateApiClients < ActiveRecord::Migration[8.0]
  def change
    create_table :api_clients do |t|
      t.string :name, null: false
      t.string :access_level, null: false

      t.timestamps
    end
  end
end
