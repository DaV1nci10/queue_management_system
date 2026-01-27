class AddGenderAndBirthDateToCustomers < ActiveRecord::Migration[8.1]
  def change
    add_column :customers, :gender, :string
    add_column :customers, :birth_date, :date
    add_column :customers, :last_visit_at, :datetime
  end
end
