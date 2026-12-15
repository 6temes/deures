require "application_system_test_case"

class PageReadyTest < ApplicationSystemTestCase
  test "a page that loads none of the app's JavaScript is ready once it has loaded" do
    visit "/up"

    assert page_ready?, "/up never reads as ready, so every visit to it waits out the full 15s"
  end

  test "an app page is not ready until Turbo has started" do
    visit "/"
    assert page_ready?

    execute_script "window.Turbo.session.started = false"

    assert_not page_ready?, "an app page read as ready without waiting for Turbo"
  end
end
