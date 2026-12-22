require "fileutils"
require "json"
require "nokogiri"
require "uri"
require "shellwords"

class StaticSiteExporter
  include Rails.application.routes.url_helpers

  DEFAULT_HOST = "www.visualhaggard.org".freeze
  DEFAULT_REQUEST_HOST = "127.0.0.1".freeze
  DEFAULT_PAGEFIND_COMMAND = "pagefind".freeze
  DEFAULT_NPX_PAGEFIND_COMMAND = "npx --yes pagefind".freeze
  PUBLIC_ROOT_FILES = %w[
    404.html
    favicon.svg
    favicon-32.png
    favicon.ico
    apple-touch-icon.png
    apple-touch-icon-precomposed.png
    robots.txt
  ].freeze
  PUBLIC_ROOT_DIRECTORIES = %w[
    hero-covers
  ].freeze

  attr_reader :output_root, :host, :request_host, :warnings, :custom_domain

  def initialize(
    output_root: Rails.root.join("dist"),
    host: DEFAULT_HOST,
    request_host: DEFAULT_REQUEST_HOST,
    precompile_assets: true,
    copy_public_assets: true,
    run_pagefind: true,
    cleanup_compiled_assets: true,
    pagefind_command: nil,
    custom_domain: nil,
    out: $stdout
  )
    @output_root = Pathname(output_root)
    @host = host
    @request_host = request_host
    @precompile_assets = precompile_assets
    @copy_public_assets = copy_public_assets
    @run_pagefind = run_pagefind
    @cleanup_compiled_assets = cleanup_compiled_assets
    @pagefind_command = pagefind_command.presence || self.class.default_pagefind_command
    @custom_domain = custom_domain.to_s.strip.presence
    @out = out
    @warnings = []
    @asset_replacements = {}
  end

  def self.default_pagefind_command
    executable_on_path?("npx") ? DEFAULT_NPX_PAGEFIND_COMMAND : DEFAULT_PAGEFIND_COMMAND
  end

  def self.executable_on_path?(command)
    ENV.fetch("PATH", "").split(File::PATH_SEPARATOR).any? do |directory|
      path = File.join(directory, command)
      File.executable?(path) && !File.directory?(path)
    end
  end

  def export!
    prepare_output_root
    precompile_assets! if @precompile_assets
    copy_public_files! if @copy_public_assets
    write_github_pages_files!
    export_routes!
    write_sitemap!
    write_llms_txt!
    index_search! if @run_pagefind
    write_report!
  ensure
    cleanup_compiled_assets! if @precompile_assets && @cleanup_compiled_assets
  end

  def default_url_options
    { host: host }
  end

  def route_specs
    @route_specs ||= begin
      specs = [
        RouteSpec.new(request_path: root_path, output_path: output_path_for(root_path)),
        RouteSpec.new(request_path: biography_path, output_path: output_path_for(biography_path)),
        RouteSpec.new(request_path: editors_statement_path, output_path: output_path_for(editors_statement_path)),
        RouteSpec.new(request_path: search_path, output_path: output_path_for(search_path)),
        RouteSpec.new(request_path: illustrations_path, output_path: output_path_for(illustrations_path)),
        RouteSpec.new(request_path: covers_path, output_path: output_path_for(covers_path)),
        RouteSpec.new(request_path: original_illustrations_path, output_path: output_path_for(original_illustrations_path)),
        RouteSpec.new(request_path: periodicals_path, output_path: output_path_for(periodicals_path)),
        RouteSpec.new(request_path: illustrators_path, output_path: output_path_for(illustrators_path)),
        RouteSpec.new(request_path: engravers_path, output_path: output_path_for(engravers_path)),
        RouteSpec.new(request_path: novels_path, output_path: output_path_for(novels_path))
      ]

      (2..novel_total_pages).each do |page_number|
        request_path = "#{novels_path}?page=#{page_number}"
        specs << RouteSpec.new(request_path: request_path, output_path: output_path_for(request_path))
      end

      Novel.publicly_visible.order(:id).pluck(:id).each do |id|
        path = novel_path(id)
        specs << RouteSpec.new(request_path: path, output_path: output_path_for(path))
      end

      Edition.includes(:novel).order(:id).find_each do |edition|
        next if edition.synthetic_placeholder?
        next if edition.novel.synthetic_placeholder?

        path = edition_path(edition)
        specs << RouteSpec.new(request_path: path, output_path: output_path_for(path))
      end

      Illustration.browseable.order(:id).pluck(:id).each do |id|
        path = illustration_path(id)
        specs << RouteSpec.new(request_path: path, output_path: output_path_for(path))
      end

      Illustrator.publicly_visible.order(:id).pluck(:id).each do |id|
        path = illustrator_path(id)
        specs << RouteSpec.new(request_path: path, output_path: output_path_for(path))
      end

      Periodical.all.each do |periodical|
        path = periodical_path(periodical)
        specs << RouteSpec.new(request_path: path, output_path: output_path_for(path))
      end

      Engraver.publicly_visible.order(:id).pluck(:id).each do |id|
        path = engraver_path(id)
        specs << RouteSpec.new(request_path: path, output_path: output_path_for(path))
      end

      OriginalIllustration.order(:id).pluck(:id).each do |id|
        path = original_illustration_path(id)
        specs << RouteSpec.new(request_path: path, output_path: output_path_for(path))
      end

      specs
    end
  end

  def output_path_for(request_path)
    uri = URI.parse(request_path)
    path = uri.path.presence || "/"
    query = Rack::Utils.parse_nested_query(uri.query)

    if path == novels_path && query["page"].present?
      page_number = query["page"].to_i
      return output_root.join("novels", "page", page_number.to_s, "index.html")
    end

    return output_root.join("index.html") if path == "/"

    segments = path.sub(%r{\A/}, "").split("/").reject(&:blank?)
    output_root.join(*segments, "index.html")
  end

  def rewrite_html_for_static(html)
    document = Nokogiri::HTML5(html)

    document.css("a[href]").each do |node|
      rewritten = rewrite_internal_path(node["href"])
      node["href"] = rewritten if rewritten.present?
    end

    document.css("form[action]").each do |node|
      rewritten = rewrite_internal_path(node["action"])
      node["action"] = rewritten if rewritten.present?
    end

    rewritten_html = document.to_html
    apply_asset_replacements(rewritten_html)
  end

  private

  RouteSpec = Struct.new(:request_path, :output_path, keyword_init: true)

  def prepare_output_root
    FileUtils.rm_rf(output_root)
    FileUtils.mkdir_p(output_root)
  end

  def precompile_assets!
    @out.puts "Precompiling assets for static export..."

    env = {
      "RAILS_ENV" => "production",
      "SECRET_KEY_BASE_DUMMY" => ENV.fetch("SECRET_KEY_BASE_DUMMY", "1"),
      "AWS_EC2_METADATA_DISABLED" => ENV.fetch("AWS_EC2_METADATA_DISABLED", "true")
    }

    success = system(env, "bin/rails", "assets:precompile", chdir: Rails.root.to_s)
    raise "Asset precompile failed" unless success

    load_asset_replacements!
  end

  def copy_public_files!
    PUBLIC_ROOT_FILES.each do |filename|
      source = Rails.root.join("public", filename)
      next unless source.exist?

      destination = output_root.join(filename)
      FileUtils.mkdir_p(destination.dirname)
      FileUtils.cp(source, destination)
    end

    PUBLIC_ROOT_DIRECTORIES.each do |directory|
      source = Rails.root.join("public", directory)
      next unless source.exist?

      FileUtils.cp_r(source, output_root.join(directory))
    end

    assets_source = Rails.root.join("public", "assets")
    return unless assets_source.exist?

    FileUtils.cp_r(assets_source, output_root.join("assets"))
  end

  def write_github_pages_files!
    output_root.join(".nojekyll").write("")
    return if custom_domain.blank?

    output_root.join("CNAME").write("#{custom_domain}\n")
  end

  def export_routes!
    session = ActionDispatch::Integration::Session.new(Rails.application)
    session.host! request_host

    route_specs.each_with_index do |route_spec, index|
      @out.puts "[#{index + 1}/#{route_specs.size}] Exporting #{route_spec.request_path}"
      session.get(route_spec.request_path)

      unless session.response.successful?
        raise "Static export failed for #{route_spec.request_path} (status #{session.response.status})"
      end

      html = rewrite_html_for_static(session.response.body)
      capture_warnings(route_spec.request_path, html)

      FileUtils.mkdir_p(route_spec.output_path.dirname)
      route_spec.output_path.write(html)
    end
  end

  def site_url
    "https://#{host}"
  end

  # Public URL (with trailing slash) for an exported route.
  def public_url_for(route_spec)
    relative = route_spec.output_path.relative_path_from(output_root).dirname.to_s
    relative == "." ? "#{site_url}/" : "#{site_url}/#{relative}/"
  end

  def sitemap_route_specs
    excluded = [search_path].map { |path| output_path_for(path) }
    route_specs.reject { |route_spec| excluded.include?(route_spec.output_path) }
  end

  def write_sitemap!
    urls = sitemap_route_specs.map { |route_spec| public_url_for(route_spec) }.uniq
    builder = Nokogiri::XML::Builder.new(encoding: "UTF-8") do |xml|
      xml.urlset(xmlns: "http://www.sitemaps.org/schemas/sitemap/0.9") do
        urls.each do |url|
          xml.url { xml.loc url }
        end
      end
    end

    output_root.join("sitemap.xml").write(builder.to_xml)
  end

  def write_llms_txt!
    novels = Novel.publicly_visible.order(:name).to_a
    illustrators = Illustrator.publicly_visible.order(:name).to_a
    illustration_count = Illustration.browseable.count
    edition_count = Edition.publicly_visible.count

    lines = []
    lines << "# Visual Haggard: The Illustration Archive"
    lines << ""
    lines << "> A scholarly digital archive, edited by Kate Holterhoff, that collects and curates the " \
             "illustrations from H. Rider Haggard's (1856–1925) novels in their serialized periodical " \
             "and book editions. It currently holds #{illustration_count} illustrations from " \
             "#{edition_count} editions of #{novels.size} works by #{illustrators.size} illustrators."
    lines << ""
    lines << "Each illustration page records its artist, edition, page number, publication date, publisher, " \
             "publication city, and image source, and links to its novel, edition, and illustrator pages. " \
             "Many illustrations also link to digitized copies of the text on Google Books, Project Gutenberg, " \
             "or the Internet Archive."
    lines << ""
    lines << "## About the archive"
    lines << ""
    lines << "- [Editor's Statement](#{site_url}/editors_statement/): Kate Holterhoff's scholarly essay on why Haggard's illustrations matter, illustration studies, and the digital humanities (2015)"
    lines << "- [Biography of H. Rider Haggard](#{site_url}/biography/): The author's life and career"
    lines << "- [Novels](#{site_url}/novels/): All works in the archive, by illustrated edition"
    lines << "- [Illustrators](#{site_url}/illustrators/): The artists who illustrated Haggard's fiction"
    lines << "- [Engravers and Printers](#{site_url}/engravers/): The engravers and process firms who made the printing blocks"
    lines << "- [Illustrations](#{site_url}/illustrations/): Browse individual illustrations"
    lines << "- [Periodicals](#{site_url}/periodicals/): The magazines and newspapers that serialized and illustrated Haggard's fiction, with their illustrations by issue"
    lines << "- [Covers and Jackets](#{site_url}/covers/): Book and magazine covers, boards, and dust jackets, in publication order"
    lines << "- [Original Artwork](#{site_url}/original_illustrations/): Surviving drawings and paintings behind the printed illustrations"
    lines << "- [Sitemap](#{site_url}/sitemap.xml): Every page in the archive"
    lines << ""
    lines << "## How to cite"
    lines << ""
    lines << "Holterhoff, Kate, ed. *Visual Haggard: The Illustration Archive*. #{site_url}/. " \
             "Cite individual illustrations by title, illustrator, edition, and page number, using the illustration page's URL."
    lines << ""
    lines << "## Works"
    lines << ""
    novels.each do |novel|
      label = novel.short_story? ? "short story" : "novel"
      lines << "- [#{novel.name}](#{site_url}/novels/#{novel.id}/): #{label} by H. Rider Haggard"
    end
    lines << ""
    lines << "## Illustrators"
    lines << ""
    illustrators.each do |illustrator|
      lines << "- [#{illustrator.name}](#{site_url}/illustrators/#{illustrator.id}/)"
    end

    output_root.join("llms.txt").write(lines.join("\n") + "\n")
  end

  def index_search!
    @out.puts "Building Pagefind search index..."

    success = system(*Shellwords.split(@pagefind_command.to_s), "--site", output_root.to_s)
    return if success

    warnings << "Pagefind indexing failed. Install the Pagefind binary or set PAGEFIND_CMD before publishing static search."
  rescue Errno::ENOENT
    warnings << "Pagefind binary not found. Install the Pagefind binary or set PAGEFIND_CMD before publishing static search."
  end

  def capture_warnings(request_path, html)
    if html.include?("/rails/active_storage/")
      warnings << "Active Storage route detected in #{request_path}. Static publish requires a durable public image URL."
    end
  end

  def write_report!
    report_lines = []
    report_lines << "Static export completed at #{Time.current.iso8601}"
    report_lines << "Host: #{host}"
    report_lines << "Request host: #{request_host}"
    report_lines << "Exported routes: #{route_specs.size}"
    report_lines << "Custom domain: #{custom_domain}" if custom_domain.present?

    if warnings.any?
      report_lines << ""
      report_lines << "Warnings:"
      warnings.uniq.each do |warning|
        report_lines << "- #{warning}"
      end
    end

    output_root.join("static_export_report.txt").write(report_lines.join("\n") + "\n")
  end

  def cleanup_compiled_assets!
    generated_paths = [
      Rails.root.join("public", "assets"),
      Rails.root.join("tmp", "cache", "assets")
    ]

    removed_any = generated_paths.any?(&:exist?)
    generated_paths.each do |path|
      FileUtils.rm_rf(path) if path.exist?
    end

    @out.puts "Cleaned generated asset directories for local development." if removed_any
  end

  def novel_total_pages
    @novel_total_pages ||= ((Novel.count.to_f / Novel::ARCHIVE_PAGE_SIZE).ceil).clamp(1, Float::INFINITY)
  end

  def load_asset_replacements!
    manifest_path = Dir[Rails.root.join("public", "assets", ".sprockets-manifest-*.json").to_s]
      .max_by { |path| File.mtime(path) }
    return unless manifest_path.present?

    manifest = JSON.parse(File.read(manifest_path))
    logical_assets = manifest.fetch("assets", {})
    files = manifest.fetch("files", {})

    @asset_replacements = files.each_with_object({}) do |(digested_name, metadata), replacements|
      logical_path = metadata["logical_path"]
      next if logical_path.blank?

      current_digested_name = logical_assets[logical_path]
      next if current_digested_name.blank? || current_digested_name == digested_name

      replacements["/assets/#{digested_name}"] = "/assets/#{current_digested_name}"
    end
  end

  def apply_asset_replacements(html)
    return html if @asset_replacements.empty?

    rewritten_html = html.dup
    @asset_replacements.sort_by { |old_path, _| -old_path.length }.each do |old_path, new_path|
      rewritten_html.gsub!(old_path, new_path)
    end
    rewritten_html
  end

  def rewrite_internal_path(value)
    return value if value.blank?
    return value unless value.start_with?("/")

    return value if value.start_with?("//")

    uri = URI.parse(value)
    return static_page_path(uri) unless uri.path == novels_path

    query = Rack::Utils.parse_nested_query(uri.query)
    return static_page_path(uri) if query["page"].blank?

    page_number = query["page"].to_i
    rewritten = page_number <= 1 ? "#{novels_path}/" : "/novels/page/#{page_number}/"
    rewritten += "##{uri.fragment}" if uri.fragment.present?
    rewritten
  rescue URI::InvalidURIError
    value
  end

  # Every exported page is a directory index, so GitHub Pages answers
  # "/novels/63" with a 301 to "/novels/63/". Linking to the slashed form
  # directly saves crawlers a redirect hop for every internal link.
  def static_page_path(uri)
    path = uri.path.to_s
    last_segment = path.split("/").last.to_s
    file_like = last_segment.include?(".")
    unless path.end_with?("/") || file_like || path.start_with?("/admin", "/rails/")
      path = "#{path}/"
    end

    rewritten = path
    rewritten += "?#{uri.query}" if uri.query.present?
    rewritten += "##{uri.fragment}" if uri.fragment.present?
    rewritten
  end
end
