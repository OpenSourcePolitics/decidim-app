# frozen_string_literal: true

# Chrome 158 rejects the "*" origin that Capybara 3.40.0 passes to Storage.clearDataForOrigin when it resets the
# session after each example, so every system spec fails in its teardown with "invalid argument: * is not a valid URL"
# (https://github.com/teamcapybara/capybara/issues/2865). This applies the fix merged upstream in teamcapybara/capybara
# 0a1a87b: on that error, clear all cookies and the local storage of the page being reset. Remove it once Capybara is
# upgraded past 3.40.0.
if Gem.loaded_specs["capybara"].version <= Gem::Version.new("3.40.0")
  require "capybara/selenium/driver"
  require "capybara/selenium/driver_specializations/chrome_driver"

  module CapybaraChromeResetWithoutWildcardOrigin
    def reset!
      @origin_to_clear = current_origin_to_clear
      super
    ensure
      @origin_to_clear = nil
    end

    private

    def execute_cdp(cmd, params = {})
      super
    rescue Selenium::WebDriver::Error::InvalidArgumentError
      raise unless cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"

      super("Network.clearBrowserCookies")
      return unless @origin_to_clear && params[:storageTypes].to_s.split(",").include?("local_storage")

      super("Storage.clearDataForOrigin", origin: @origin_to_clear, storageTypes: "local_storage")
    end

    def current_origin_to_clear
      return unless @browser

      origin = Addressable::URI.parse(current_url)&.origin
      origin if origin&.start_with?("http")
    rescue StandardError
      nil
    end
  end

  Capybara::Selenium::Driver::ChromeDriver.prepend(CapybaraChromeResetWithoutWildcardOrigin)
end
