class AddPrintingDetailsToIllustrations < ActiveRecord::Migration[7.1]
  # How each image was printed, and the engraver or process house that made the
  # printing surface (as distinct from the illustrator who drew the design).
  def change
    add_column :illustrations, :printing_type, :string
    add_column :illustrations, :printing_type_certainty, :string
    add_column :illustrations, :print_maker, :string
    add_column :illustrations, :print_maker_mark, :string
    add_index :illustrations, :printing_type
    add_index :illustrations, :print_maker
  end
end
