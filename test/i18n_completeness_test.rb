require "test_helper"

# Fails the build when files in config/locales drift apart: every locale
# must define exactly the same keys as the default locale, with no blank
# values, and each translation must use the same %{interpolation} variable
# names as its default-locale counterpart.
#
# Note: en and es share the one/other plural forms. If a locale with
# different plural categories (e.g. ru, ar) is ever added, the key-parity
# check needs to learn about CLDR plural forms.
class I18nCompletenessTest < ActiveSupport::TestCase
  # The app's own words. hearth_auth.en.yml (the sign-in pages' words)
  # is English only for now; I18n falls back to it.
  LOCALE_FILES = Rails.root.glob("config/locales/{en,es}.yml")
  # Spanish spells out its day and month names; English gets Rails' own.
  LOCALE_OWN = /\Adate\.(day_names|abbr_day_names|month_names|abbr_month_names)\z/

  test "a locale file exists for every available locale" do
    assert_equal I18n.available_locales.map(&:to_s).sort, translations.keys.sort,
      "config/locales must have exactly one top-level entry per available locale"
  end

  test "every locale defines exactly the same keys as the default locale" do
    reference = translations.fetch(default_locale).keys

    translations.each do |locale, entries|
      next if locale == default_locale

      missing = reference - entries.keys
      extra = entries.keys - reference - entries.keys.grep(LOCALE_OWN)
      assert_empty missing, "#{locale} is missing translations for: #{missing.join(', ')}"
      assert_empty extra, "#{locale} has keys not present in #{default_locale}: #{extra.join(', ')}"
    end
  end

  test "no translation is blank" do
    translations.each do |locale, entries|
      blank = entries.select { |_, value| value.to_s.strip.empty? }.keys
      assert_empty blank, "#{locale} has blank translations for: #{blank.join(', ')}"
    end
  end

  test "interpolation variables match the default locale" do
    reference = translations.fetch(default_locale)

    translations.each do |locale, entries|
      next if locale == default_locale

      entries.each do |key, value|
        next unless reference.key?(key)

        expected = interpolation_variables(reference[key])
        actual = interpolation_variables(value)
        assert_equal expected, actual,
          "#{locale}: '#{key}' must use the same %{...} variables as the #{default_locale} version"
      end
    end
  end

  private

  def default_locale = I18n.default_locale.to_s

  # { "en" => { "flash.games.created" => "Game created. ...", ... }, ... }
  def translations
    @translations ||= LOCALE_FILES.each_with_object({}) do |file, result|
      YAML.load_file(file).each do |locale, tree|
        result[locale] = flatten_keys(tree || {}).except("language_name")
      end
    end
  end

  def flatten_keys(hash, prefix = nil)
    hash.flat_map do |key, value|
      full_key = [ prefix, key ].compact.join(".")
      value.is_a?(Hash) ? flatten_keys(value, full_key).to_a : [ [ full_key, value ] ]
    end.to_h
  end

  def interpolation_variables(value)
    value.to_s.scan(/%\{(\w+)\}/).flatten.sort
  end
end
