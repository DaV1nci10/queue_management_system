class CreateManagerServices < ActiveRecord::Migration[8.1]
  def change
    create_table :manager_services do |t|
      t.references :manager, null: false, foreign_key: true
      t.references :service, null: false, foreign_key: true

      t.timestamps
    end
  end
end
