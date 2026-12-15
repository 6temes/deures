require "test_helper"

# Capybara 3.40.0 ends each Chrome session reset with `Storage.clearDataForOrigin origin: "*"`,
# which Chrome 158 rejects as an invalid origin, so every system test errors in teardown. This
# keeps the reset's effect (no cookie or storage reaches the next test) without the wildcard.
# It refuses any other Capybara version, so the upgrade that might carry the fix is the one that
# asks whether this is still needed.
raise "Capybara #{Capybara::VERSION}: check whether ChromeResetWithoutWildcardOrigin is still needed" unless Capybara::VERSION == "3.40.0"

module ChromeResetWithoutWildcardOrigin
  def reset!
    return unless @browser

    switch_to_window window_handles.first
    window_handles.slice(1..).each { close_window it }

    timer = Capybara::Helpers.timer expire_in: 10
    begin
      clear_storage
      @browser.navigate.to "about:blank"
      wait_for_empty_page timer
    rescue *unhandled_alert_errors
      accept_unhandled_reset_alert
      retry
    end

    execute_cdp "Network.clearBrowserCookies"
  end
end
Capybara::Selenium::Driver::ChromeDriver.prepend ChromeResetWithoutWildcardOrigin

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [1400, 900] do |driver_option|
    driver_option.add_argument("--disable-back-forward-cache")
    # The number pad clicks on every key press, and the suite presses a lot of keys. This mutes
    # Chrome's output only: the controller still builds its Audio, still calls play(), and the
    # rejection it swallows still happens, which is why "pressing a key plays the click" can
    # still fail when the tick breaks.
    driver_option.add_argument("--mute-audio")
    driver_option.add_argument("--disable-dev-shm-usage") if ENV["CI"]
  end

  setup do
    # Generous retry budget: the suite runs single-process against one headless
    # Chrome, so assertions race rendering when the machine is loaded (tests pass
    # in isolation but flake in the full run). A higher ceiling only costs time on
    # genuine failures; passing assertions still return as soon as they match.
    Capybara.default_max_wait_time = ENV["CI"] ? 10 : 5
  end

  private

  # The Capybara twin of ActiveSupport::TestCase#assert_progress: one star per card, filled for
  # the cleared ones.
  def assert_progress(cleared:, of:)
    assert_selector "#progress", visible: :all
    assert_selector "#progress svg.pip", count: of
    assert_selector "#progress svg.pip-lit", count: cleared
  end

  def visit(...)
    super
    wait_for_page_ready
  end

  # Wait until the page's importmap-loaded JS is interactive before a test touches
  # it. visit() returns once the HTML is parsed, but Turbo and the Stimulus
  # controllers load as separate async module requests afterwards — clicking a
  # link or firing a Stimulus action before they're wired up is the root cause of
  # this suite's historical flakiness.
  #
  # We poll for: document fully loaded, Turbo's session started, Stimulus
  # present, and every on-page controller connected. A transient JavascriptError
  # (JS context torn down mid-navigation) means "not ready yet" and is retried
  # per-poll — it must never abandon the whole wait, which is exactly the bug
  # that let tests race ahead. The 15s cap is headroom for slow CI loads; the
  # common case exits in well under a second.
  #
  # Turbo's session, not just the global: window.Turbo is assigned before
  # start() runs, and start() is what installs the click and submit listeners.
  # Waiting on the global alone let a click reach a page Turbo was not yet
  # intercepting, so a button_to submitted natively and its turbo_confirm dialog
  # never opened.
  #
  # A page still not ready after 15s is left to the test's assertions to report.
  def wait_for_page_ready
    poll_until(15) { page_ready? }
  end

  # Returns the block's first truthy result, or false once the time is up. The deadline is
  # checked between browser calls, never during one: Timeout.timeout raises into whatever call
  # is in flight, and an interrupted call leaves the driver's connection answering every later
  # command with the previous command's response.
  def poll_until(seconds)
    timer = Capybara::Helpers.timer(expire_in: seconds)
    until (result = yield)
      return false if timer.expired?
      sleep 0.05
    end
    result
  end

  # A page without the importmap (the Rails health check at /up) never loads Turbo or Stimulus, so
  # it is ready once loaded.
  def page_ready?
    page.evaluate_script(<<~JS)
      document.readyState === 'complete' && (
        !document.querySelector('script[type="importmap"]') ||
        window.Turbo?.session?.started === true &&
        typeof window.Stimulus !== 'undefined' &&
        [...document.querySelectorAll('[data-controller]')].every(el =>
          el.dataset.controller.split(' ').every(id =>
            window.Stimulus.getControllerForElementAndIdentifier(el, id)
          )
        )
      )
    JS
  rescue Selenium::WebDriver::Error::JavascriptError
    false
  end
end
