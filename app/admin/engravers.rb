ActiveAdmin.register Engraver do
  menu label: "Engravers and Printers"
  permit_params :name, :kind, :bio, :illustrator_id

  includes :illustrations
  filter :name
  filter :kind, as: :select, collection: -> { Engraver::KINDS.invert }

  index do
    selectable_column
    id_column
    column :name
    column(:kind) { |engraver| engraver.kind_label }
    column("Illustrations") { |engraver| engraver.illustrations.size }
    actions
  end

  show do
    attributes_table do
      row :id
      row :name
      row(:kind) { |engraver| engraver.kind_label }
      row :illustrator
      row :bio
      row("Illustrations") { |engraver| engraver.illustrations.size }
    end
  end

  form do |f|
    f.semantic_errors
    f.inputs do
      f.input :name
      f.input :kind, as: :radio, collection: Engraver::KINDS.invert
      f.input :illustrator, hint: "Only for someone who also drew illustrations in the archive.", collection: Illustrator.order(:name)
      f.input :bio, input_html: { rows: 12 }
    end
    f.actions
  end
end
