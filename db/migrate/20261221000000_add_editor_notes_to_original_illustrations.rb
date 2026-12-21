class AddEditorNotesToOriginalIllustrations < ActiveRecord::Migration[7.1]
  def change
    add_column :original_illustrations, :editor_notes, :text
  end
end
