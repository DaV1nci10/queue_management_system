# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_01_25_192400) do
  create_table "branch_services", force: :cascade do |t|
    t.boolean "active", default: true
    t.integer "branch_id", null: false
    t.datetime "created_at", null: false
    t.integer "service_id", null: false
    t.datetime "updated_at", null: false
    t.index ["branch_id", "service_id"], name: "index_branch_services_on_branch_id_and_service_id", unique: true
    t.index ["branch_id"], name: "index_branch_services_on_branch_id"
    t.index ["service_id"], name: "index_branch_services_on_service_id"
  end

  create_table "branches", force: :cascade do |t|
    t.boolean "active", default: true
    t.string "address"
    t.string "code", null: false
    t.datetime "created_at", null: false
    t.boolean "is_premium", default: false
    t.string "name", null: false
    t.datetime "updated_at", null: false
    t.index ["active"], name: "index_branches_on_active"
    t.index ["code"], name: "index_branches_on_code", unique: true
  end

  create_table "customers", force: :cascade do |t|
    t.date "birth_date"
    t.datetime "created_at", null: false
    t.string "crm_id"
    t.string "gender"
    t.string "iin", null: false
    t.datetime "last_visit_at"
    t.string "name"
    t.string "phone"
    t.string "segment"
    t.datetime "updated_at", null: false
    t.index ["crm_id"], name: "index_customers_on_crm_id"
    t.index ["iin"], name: "index_customers_on_iin", unique: true
  end

  create_table "manager_services", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.integer "manager_id", null: false
    t.integer "service_id", null: false
    t.datetime "updated_at", null: false
    t.index ["manager_id"], name: "index_manager_services_on_manager_id"
    t.index ["service_id"], name: "index_manager_services_on_service_id"
  end

  create_table "managers", force: :cascade do |t|
    t.boolean "active", default: true
    t.integer "branch_id", null: false
    t.datetime "created_at", null: false
    t.string "email", null: false
    t.string "name", null: false
    t.string "role"
    t.datetime "updated_at", null: false
    t.index ["active"], name: "index_managers_on_active"
    t.index ["branch_id"], name: "index_managers_on_branch_id"
    t.index ["email"], name: "index_managers_on_email", unique: true
  end

  create_table "services", force: :cascade do |t|
    t.boolean "active", default: true
    t.string "code", null: false
    t.datetime "created_at", null: false
    t.integer "estimated_duration_minutes", default: 15
    t.string "name", null: false
    t.string "segment"
    t.datetime "updated_at", null: false
    t.index ["active"], name: "index_services_on_active"
    t.index ["code"], name: "index_services_on_code", unique: true
    t.index ["segment"], name: "index_services_on_segment"
  end

  create_table "ticket_services", force: :cascade do |t|
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.integer "manager_id"
    t.integer "position", default: 1
    t.string "result"
    t.integer "service_id", null: false
    t.datetime "started_at"
    t.string "status", default: "pending"
    t.integer "ticket_id", null: false
    t.datetime "updated_at", null: false
    t.index ["manager_id"], name: "index_ticket_services_on_manager_id"
    t.index ["service_id"], name: "index_ticket_services_on_service_id"
    t.index ["status"], name: "index_ticket_services_on_status"
    t.index ["ticket_id", "position"], name: "index_ticket_services_on_ticket_id_and_position"
    t.index ["ticket_id"], name: "index_ticket_services_on_ticket_id"
  end

  create_table "tickets", force: :cascade do |t|
    t.integer "branch_id", null: false
    t.datetime "called_at"
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.integer "customer_id", null: false
    t.boolean "is_priority", default: false
    t.string "number", null: false
    t.string "priority_reason"
    t.datetime "served_at"
    t.string "status", default: "waiting"
    t.datetime "updated_at", null: false
    t.index ["branch_id", "status", "created_at"], name: "index_tickets_on_branch_id_and_status_and_created_at"
    t.index ["branch_id", "status", "is_priority", "created_at"], name: "index_tickets_on_queue_position", where: "status = 'waiting'"
    t.index ["branch_id"], name: "index_tickets_on_branch_id"
    t.index ["customer_id"], name: "index_tickets_on_customer_id"
    t.index ["number"], name: "index_tickets_on_number"
    t.index ["status"], name: "index_tickets_on_status"
  end

  add_foreign_key "branch_services", "branches"
  add_foreign_key "branch_services", "services"
  add_foreign_key "manager_services", "managers"
  add_foreign_key "manager_services", "services"
  add_foreign_key "managers", "branches"
  add_foreign_key "ticket_services", "managers"
  add_foreign_key "ticket_services", "services"
  add_foreign_key "ticket_services", "tickets"
  add_foreign_key "tickets", "branches"
  add_foreign_key "tickets", "customers"
end
