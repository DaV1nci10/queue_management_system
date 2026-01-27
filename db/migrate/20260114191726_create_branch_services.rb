class CreateBranchServices < ActiveRecord::Migration[8.1]
  def change
    create_table :branch_services do |t|
      t.references :branch, null: false, foreign_key: true
      t.references :service, null: false, foreign_key: true
      t.boolean :active, default: true

      t.timestamps
    end

    add_index :branch_services, [:branch_id, :service_id], unique: true
  end
end
