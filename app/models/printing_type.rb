# The controlled vocabulary for how an illustration was printed. Terms follow
# Gascoigne's "How to Identify Prints" and the Getty Art & Architecture
# Thesaurus, grouped by the kind of printing surface.
class PrintingType
  attr_reader :name, :family, :definition

  def initialize(name, family, definition)
    @name = name
    @family = family
    @definition = definition
  end

  def slug
    name.parameterize
  end

  ALL = [
    ["Woodcut", "Relief, cut by hand", "Design cut with a knife into the side grain of a plank."],
    ["Wood engraving", "Relief, cut by hand", "Design engraved with a burin into the end grain of a hard wood block; the standard method for Victorian magazines and books."],
    ["Color wood engraving", "Relief, cut by hand", "Wood engraving printed in colors from several blocks (chromoxylography)."],
    ["Line block", "Relief, photomechanical", "Pen drawing photographed onto metal and etched in relief; solid black line with no gray tones (line photoengraving, zinco, process block)."],
    ["Color line block", "Relief, photomechanical", "Line blocks printed in two or more flat colors."],
    ["Halftone", "Relief, photomechanical", "Painting, wash drawing, or photograph broken into a regular grid of dots by a screen and etched in relief."],
    ["Color halftone", "Relief, photomechanical", "Three or four screened blocks overprinted to build up full color."],
    ["Line and halftone combination", "Relief, photomechanical", "Line work and a halftone or mechanical tint combined in one image."],
    ["Engraving", "Intaglio", "Lines incised into a metal plate with a burin."],
    ["Etching", "Intaglio", "Lines bitten into a metal plate with acid."],
    ["Photogravure", "Intaglio", "Photographic image etched into a copper plate over an aquatint grain, giving continuous tone."],
    ["Rotogravure", "Intaglio", "Screened photogravure printed at speed from a cylinder."],
    ["Lithograph", "Planographic", "Drawn in greasy ink or crayon on stone or metal."],
    ["Chromolithograph", "Planographic", "Lithograph printed in colors from several stones."],
    ["Photolithograph", "Planographic", "Image transferred to stone or plate by photography."],
    ["Collotype", "Planographic", "Printed from reticulated gelatin, giving fine continuous tone."],
    ["Offset lithograph", "Planographic", "Photographic plate printed by way of a rubber blanket; usual for paperbacks after the Second World War."],
    ["Blocked cloth binding", "Other", "Design stamped in ink, foil, or blind on a cloth cover."],
    ["Photograph", "Other", "An original photographic print."],
    ["Undetermined", "Other", "The process cannot be told from the available scan."]
  ].map { |name, family, definition| new(name, family, definition).freeze }.freeze

  NAMES = ALL.map(&:name).freeze
  CERTAINTIES = %w[certain probable].freeze

  def self.by_family
    ALL.group_by(&:family)
  end

  def self.find(name)
    ALL.find { |type| type.name == name }
  end
end
