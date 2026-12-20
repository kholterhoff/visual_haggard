# Connects the words visitors type with the archive's controlled vocabulary.
#
# The published site searches a static index, so alternates are written into
# each illustration's hidden search text; the server-rendered search looks the
# same list up in reverse. Edit config/search_synonyms.yml to add words.
class SearchSynonyms
  WORD = /[[:alnum:]]+/
  PATH = Rails.root.join("config/search_synonyms.yml")

  class << self
    # Other words for a tag, including plurals such as "women" that a stemmer
    # would not connect to "woman".
    def alternates_for(term)
      listed = entries.fetch(term.to_s, [])
      ([term.to_s] + listed).flat_map { |word| [word, word.pluralize, word.singularize] }
                            .uniq { |word| word.downcase }
                            .reject { |word| word.casecmp?(term.to_s) }
    end

    # Every form of a typed word: "women" also finds "woman".
    def word_forms(word)
      normalized = word.to_s.downcase
      [normalized, normalized.singularize, normalized.pluralize].uniq
    end

    # Vocabulary terms whose alternates contain the typed word.
    def terms_for(word)
      word_forms(word).flat_map { |form| reverse_index.fetch(form, []) }.uniq
    end

    # Splits a query into words, keeping known phrases ("big game",
    # "half-tone") together.
    def units_in(query)
      words = query.to_s.downcase.scan(WORD)
      units = []
      until words.empty?
        size = [words.size, longest_phrase].min
        size -= 1 until size <= 1 || reverse_index.key?(words.first(size).join(" "))
        units << words.shift([size, 1].max).join(" ")
      end
      units
    end

    def entries
      @entries ||= YAML.safe_load_file(PATH).transform_values { |words| Array(words).map(&:to_s) }.freeze
    end

    private

    def reverse_index
      @reverse_index ||= entries.each_with_object({}) do |(term, words), index|
        words.map { |word| word.downcase.scan(WORD).join(" ") }.uniq.each do |phrase|
          (index[phrase] ||= []) << term
        end
      end.freeze
    end

    def longest_phrase
      @longest_phrase ||= reverse_index.keys.map { |phrase| phrase.count(" ") + 1 }.max
    end
  end
end
