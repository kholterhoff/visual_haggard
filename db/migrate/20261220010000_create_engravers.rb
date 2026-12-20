class CreateEngravers < ActiveRecord::Migration[7.1]
  # Engravers and process houses become records of their own, so each can have
  # a page and biography, credited beneath the illustrator who drew the design.
  FIRMS = [
    "André & Sleigh", "Art Reproduction Company", "C. Angerer & Göschl", "Goupil",
    "Meisenbach Company", "Meisenbach, Riffarth & Co.", "R. Taylor & Co.",
    "Swan Electric Engraving Company", "Vaus & Crampton", "Waterlow & Sons"
  ].freeze
  UNIDENTIFIED = ["B. P. Co.", "C. D.", "C. H. J.", "J. L.", "P. N.", "T. B."].freeze

  def up
    create_table :engravers do |t|
      t.string :name, null: false
      t.string :kind, null: false, default: "person"
      t.text :bio
      t.references :illustrator, foreign_key: { on_delete: :nullify }
      t.timestamps
    end
    add_index :engravers, :name, unique: true
    add_reference :illustrations, :engraver, foreign_key: { on_delete: :nullify }

    select_values("SELECT DISTINCT print_maker FROM illustrations WHERE COALESCE(print_maker, '') <> ''").each do |name|
      kind = if FIRMS.include?(name) then "firm" elsif UNIDENTIFIED.include?(name) then "unidentified" else "person" end
      execute <<~SQL.squish
        INSERT INTO engravers (name, kind, created_at, updated_at)
        VALUES (#{quote(name)}, #{quote(kind)}, NOW(), NOW())
      SQL
    end
    execute <<~SQL.squish
      UPDATE illustrations SET engraver_id = engravers.id
      FROM engravers WHERE engravers.name = illustrations.print_maker
    SQL
    remove_index :illustrations, :print_maker
    remove_column :illustrations, :print_maker
  end

  def down
    add_column :illustrations, :print_maker, :string
    add_index :illustrations, :print_maker
    execute <<~SQL.squish
      UPDATE illustrations SET print_maker = engravers.name
      FROM engravers WHERE engravers.id = illustrations.engraver_id
    SQL
    remove_reference :illustrations, :engraver, foreign_key: true
    drop_table :engravers
  end
end
