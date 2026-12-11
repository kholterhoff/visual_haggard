# Machine-readable page metadata for search engines and AI answer engines:
# meta descriptions, canonical URLs, Open Graph/Twitter cards, scholarly
# citation tags, and schema.org JSON-LD.
#
# Views opt in with:
#   content_for :description, "One- or two-sentence summary."
#   content_for :social_image, image_source   # optional
#   content_for :robots, "noindex, follow"     # optional
#   add_structured_data(hash)                  # any number of times
module SeoHelper
  SITE_URL = "https://www.visualhaggard.org".freeze
  SITE_NAME = "Visual Haggard".freeze
  SITE_FULL_NAME = "Visual Haggard: The Illustration Archive".freeze
  SITE_DESCRIPTION = "Visual Haggard: The Illustration Archive collects and curates the " \
                     "illustrations from H. Rider Haggard's novels, with bibliographic details " \
                     "for every edition, illustrator, and image.".freeze
  EDITOR_NAME = "Kate Holterhoff".freeze

  HAGGARD_PERSON = {
    "@type" => "Person",
    "@id" => "#{SITE_URL}/biography/#person",
    "name" => "H. Rider Haggard",
    "alternateName" => "Sir Henry Rider Haggard",
    "birthDate" => "1856-06-22",
    "deathDate" => "1925-05-14",
    "url" => "#{SITE_URL}/biography/",
    "sameAs" => ["https://en.wikipedia.org/wiki/H._Rider_Haggard"]
  }.freeze

  # content_for stores HTML-escaped text; return plain text so tag attributes
  # and JSON-LD escape it exactly once.
  def content_for_text(name)
    return "" unless content_for?(name)

    CGI.unescapeHTML(content_for(name).to_s).squish
  end

  def full_page_title
    title = content_for_text(:title)
    return SITE_FULL_NAME if title.blank? || title == SITE_NAME

    "#{title} - #{SITE_NAME}"
  end

  def page_description
    content_for_text(:description).presence || SITE_DESCRIPTION
  end

  # Canonical URL in the form the static site serves (trailing slash).
  def canonical_url(path = request.path)
    path = path.to_s.split("?").first.presence || "/"

    page = request.query_parameters["page"].to_i
    path = "/novels/page/#{page}" if path.chomp("/") == "/novels" && page > 1

    path = "#{path}/" unless path.end_with?("/")
    "#{SITE_URL}#{path}"
  end

  def absolute_url(path_or_url)
    value = path_or_url.to_s
    return if value.blank?
    return value if value.match?(%r{\Ahttps?://}i)
    return "https:#{value}" if value.start_with?("//")

    "#{SITE_URL}#{value.start_with?('/') ? value : "/#{value}"}"
  end

  # Absolute URL for an image source accepted by public_asset_url.
  def absolute_image_url(source)
    return if source.blank?

    absolute_url(public_asset_url(source))
  end

  def add_structured_data(data)
    return if data.blank?

    (@structured_data ||= []) << data
  end

  def seo_head_tags
    url = canonical_url
    title = full_page_title
    description = page_description
    image = content_for?(:social_image) ? content_for(:social_image).to_s.strip.presence : nil

    tags = []
    tags << tag.meta(name: "description", content: description)
    tags << tag.meta(name: "robots", content: content_for(:robots)) if content_for?(:robots)
    tags << tag.link(rel: "canonical", href: url)
    tags << tag.meta(property: "og:site_name", content: SITE_FULL_NAME)
    tags << tag.meta(property: "og:type", content: content_for?(:og_type) ? content_for(:og_type).to_s.strip : "website")
    tags << tag.meta(property: "og:title", content: title)
    tags << tag.meta(property: "og:description", content: description)
    tags << tag.meta(property: "og:url", content: url)
    tags << tag.meta(property: "og:locale", content: "en_US")
    tags << tag.meta(property: "og:image", content: image) if image
    tags << tag.meta(name: "twitter:card", content: image ? "summary_large_image" : "summary")
    tags << tag.meta(name: "twitter:title", content: title)
    tags << tag.meta(name: "twitter:description", content: description)
    tags << tag.meta(name: "twitter:image", content: image) if image
    tags << tag.link(rel: "sitemap", type: "application/xml", href: "/sitemap.xml")
    tags << content_for(:citation_meta) if content_for?(:citation_meta)

    safe_join(tags, "\n    ")
  end

  def structured_data_tags
    items = [website_structured_data, *Array(@structured_data)]
    safe_join(items.map { |item| json_ld_tag(item) }, "\n    ")
  end

  def json_ld_tag(data)
    payload = { "@context" => "https://schema.org" }.merge(data.deep_stringify_keys)
    tag.script(json_escape(JSON.generate(payload)).html_safe, type: "application/ld+json")
  end

  def website_structured_data
    {
      "@type" => "WebSite",
      "@id" => "#{SITE_URL}/#website",
      "name" => SITE_FULL_NAME,
      "alternateName" => SITE_NAME,
      "url" => "#{SITE_URL}/",
      "description" => SITE_DESCRIPTION,
      "inLanguage" => "en",
      "about" => HAGGARD_PERSON.slice("@type", "@id", "name"),
      "editor" => editor_structured_data,
      "potentialAction" => {
        "@type" => "SearchAction",
        "target" => { "@type" => "EntryPoint", "urlTemplate" => "#{SITE_URL}/search/?q={search_term_string}" },
        "query-input" => "required name=search_term_string"
      }
    }
  end

  def editor_structured_data
    { "@type" => "Person", "name" => EDITOR_NAME }
  end

  def website_reference
    { "@type" => "WebSite", "@id" => "#{SITE_URL}/#website", "name" => SITE_FULL_NAME }
  end

  def haggard_reference
    HAGGARD_PERSON.slice("@type", "@id", "name")
  end

  # items: [[name, path_or_nil], ...]; the last item may omit its path.
  def breadcrumb_structured_data(items)
    {
      "@type" => "BreadcrumbList",
      "itemListElement" => items.each_with_index.map do |(name, path), index|
        entry = { "@type" => "ListItem", "position" => index + 1, "name" => name.to_s }
        entry["item"] = path.present? ? canonical_path_url(path) : canonical_url
        entry
      end
    }
  end

  def canonical_path_url(path)
    path = path.to_s
    path = "#{path}/" unless path.end_with?("/")
    absolute_url(path)
  end

  def illustrator_reference(illustrator, fallback_name: nil)
    if illustrator.present? && !illustrator.synthetic_placeholder?
      { "@type" => "Person", "name" => illustrator.name, "url" => canonical_path_url(illustrator_path(illustrator)) }
    elsif fallback_name.present?
      { "@type" => "Person", "name" => fallback_name }
    end
  end

  def novel_reference(novel)
    {
      "@type" => "Book",
      "name" => novel.name,
      "author" => haggard_reference,
      "url" => canonical_path_url(novel_path(novel))
    }
  end

  def edition_reference(edition)
    data = {
      "@type" => "Book",
      "name" => edition.display_title,
      "url" => canonical_path_url(edition_path(edition)),
      "exampleOfWork" => novel_reference(edition.novel)
    }
    data["datePublished"] = edition.publication_year_value.to_s if edition.publication_year_value.present?
    data
  end

  def seo_excerpt(content, length: 300)
    plain_text_excerpt(content, length:)
  end
end
