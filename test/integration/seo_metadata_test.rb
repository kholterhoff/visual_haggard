require "test_helper"
require "tmpdir"

class SeoMetadataTest < ActionDispatch::IntegrationTest
  def json_ld_items
    css_select(%(script[type="application/ld+json"])).map { |node| JSON.parse(node.text) }
  end

  def json_ld_types
    json_ld_items.map { |item| item["@type"] }
  end

  test "home page has a full title, description, canonical URL, and website data" do
    get root_path

    assert_response :success
    assert_select "title", text: "Visual Haggard: The Illustration Archive"
    assert_select %(meta[name="description"][content*="H. Rider Haggard"])
    assert_select %(link[rel="canonical"][href="https://www.visualhaggard.org/"])
    assert_select %(meta[property="og:title"][content="Visual Haggard: The Illustration Archive"])

    website = json_ld_items.find { |item| item["@type"] == "WebSite" }
    assert_equal "https://schema.org", website["@context"]
    assert_equal "https://www.visualhaggard.org/search/?q={search_term_string}",
      website.dig("potentialAction", "target", "urlTemplate")
  end

  test "editor's statement is marked up as a scholarly article with citation tags" do
    get editors_statement_path

    assert_response :success
    assert_select %(link[rel="canonical"][href="https://www.visualhaggard.org/editors_statement/"])
    assert_select %(meta[name="citation_author"][content="Kate Holterhoff"])
    assert_select %(meta[name="citation_publication_date"][content="2015/11/04"])
    assert_select %(meta[property="og:type"][content="article"])

    assert_equal "Editor's Statement - Visual Haggard", css_select("title").first.text
    assert_includes css_select(%(meta[name="description"])).first["content"], "Kate Holterhoff's editor's statement"
    refute_includes response.body, "&amp;#39;"

    article = json_ld_items.find { |item| item["@type"] == "ScholarlyArticle" }
    assert article["description"].start_with?("Kate Holterhoff's editor's statement")
    assert_equal "Kate Holterhoff", article.dig("author", "name")
    assert_equal "2015-11-04", article["datePublished"]
    assert_includes json_ld_types, "BreadcrumbList"
  end

  test "illustration page describes the artwork, its creator, and its edition" do
    novel = Novel.create!(name: "SEO Test Novel")
    edition = novel.editions.create!(name: "SEO Test Edition", publisher: "Cassell", publication_date: "1888")
    illustrator = Illustrator.create!(name: "SEO Test Illustrator")
    illustration = edition.illustrations.create!(
      name: "A plate for SEO",
      illustrator: illustrator,
      page_number: "42",
      image_url: "https://example.com/seo-plate.jpg"
    )

    get illustration_path(illustration)

    assert_response :success
    assert_select %(meta[name="description"][content*="illustrated by SEO Test Illustrator"])
    assert_select %(meta[property="og:image"][content="https://example.com/seo-plate.jpg"])
    assert_select %(link[rel="canonical"][href="https://www.visualhaggard.org/illustrations/#{illustration.id}/"])

    artwork = json_ld_items.find { |item| item["@type"] == "VisualArtwork" }
    assert_equal "A plate for SEO", artwork["name"]
    assert_equal "SEO Test Illustrator", artwork.dig("creator", "name")
    assert_equal "SEO Test Edition", artwork.dig("isPartOf", "name")
    assert_equal "SEO Test Novel", artwork.dig("isPartOf", "exampleOfWork", "name")
    assert_equal "H. Rider Haggard", artwork.dig("about", "author", "name")

    breadcrumbs = json_ld_items.find { |item| item["@type"] == "BreadcrumbList" }
    assert_equal ["Home", "Novels", "SEO Test Novel", "SEO Test Edition", "A plate for SEO"],
      breadcrumbs["itemListElement"].map { |entry| entry["name"] }
  end

  test "novel, edition, and illustrator pages carry structured data" do
    novel = Novel.create!(name: "Structured Novel", description: "<p>A romance of lost cities.</p>")
    edition = novel.editions.create!(name: "Structured Edition", publisher: "Longmans", publication_city: "London")
    illustrator = Illustrator.create!(name: "Structured Illustrator", bio: "An artist of adventure fiction.")
    edition.illustrations.create!(name: "Structured plate", illustrator: illustrator, image_url: "https://example.com/s.jpg")

    get novel_path(novel)
    assert_select %(meta[name="description"][content="A romance of lost cities."])
    book = json_ld_items.find { |item| item["@type"] == "Book" }
    assert_equal "H. Rider Haggard", book.dig("author", "name")
    assert_equal ["Structured Edition"], book["workExample"].map { |example| example["name"] }

    get edition_path(edition)
    edition_book = json_ld_items.find { |item| item["@type"] == "Book" }
    assert_equal "Longmans", edition_book.dig("publisher", "name")
    assert_equal "London", edition_book.dig("locationCreated", "name")
    assert_equal ["Structured Illustrator"], edition_book["illustrator"].map { |person| person["name"] }

    get illustrator_path(illustrator)
    profile = json_ld_items.find { |item| item["@type"] == "ProfilePage" }
    assert_equal "Structured Illustrator", profile.dig("mainEntity", "name")
    assert_select %(meta[name="description"][content="An artist of adventure fiction."])
  end

  test "social image URLs with apostrophes are escaped only once" do
    novel = Novel.create!(name: "Apostrophe Novel")
    edition = novel.editions.create!(name: "Apostrophe Edition")
    illustration = edition.illustrations.create!(
      name: "Apostrophe plate",
      image_url: "https://example.com/wisdom's-daughter.jpg"
    )

    get illustration_path(illustration)

    assert_select %(meta[property="og:image"][content="https://example.com/wisdom's-daughter.jpg"])
    refute_includes response.body, "&amp;#39;"
  end

  test "search page is kept out of search indexes" do
    get search_path

    assert_select %(meta[name="robots"][content="noindex, follow"])
  end

  test "novel pagination canonicalizes to the static page path" do
    get novels_path, params: { page: 2 }

    assert_select %(link[rel="canonical"][href="https://www.visualhaggard.org/novels/page/2/"])
  end

  test "static export writes a sitemap and llms.txt" do
    novel = Novel.create!(name: "Sitemap Novel")
    edition = novel.editions.create!(name: "Sitemap Edition")
    edition.illustrations.create!(name: "Sitemap plate", image_url: "https://example.com/sitemap.jpg")

    Dir.mktmpdir do |dir|
      StaticSiteExporter.new(
        output_root: Pathname(dir),
        precompile_assets: false,
        copy_public_assets: false,
        run_pagefind: false,
        out: StringIO.new
      ).export!

      sitemap = Nokogiri::XML(Pathname(dir).join("sitemap.xml").read)
      sitemap.remove_namespaces!
      locs = sitemap.xpath("//url/loc").map(&:text)

      assert_includes locs, "https://www.visualhaggard.org/"
      assert_includes locs, "https://www.visualhaggard.org/editors_statement/"
      assert_includes locs, "https://www.visualhaggard.org/novels/#{novel.id}/"
      assert_includes locs, "https://www.visualhaggard.org/editions/#{edition.id}/"
      refute_includes locs, "https://www.visualhaggard.org/search/"

      llms = Pathname(dir).join("llms.txt").read
      assert llms.start_with?("# Visual Haggard: The Illustration Archive")
      assert_includes llms, "[Sitemap Novel](https://www.visualhaggard.org/novels/#{novel.id}/)"
      assert_includes llms, "## How to cite"
    end
  end
end
