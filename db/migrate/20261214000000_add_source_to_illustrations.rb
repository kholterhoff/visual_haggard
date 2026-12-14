class AddSourceToIllustrations < ActiveRecord::Migration[7.1]
  # Credit (collection or library) now belongs to each illustration, so two
  # collectors' images can share an edition and still be attributed separately.
  # Existing illustrations inherit their edition's source.
  def up
    add_column :illustrations, :source, :string

    execute <<~SQL.squish
      UPDATE illustrations
      SET source = editions.source
      FROM editions
      WHERE editions.id = illustrations.edition_id
    SQL
  end

  def down
    remove_column :illustrations, :source
  end
end
