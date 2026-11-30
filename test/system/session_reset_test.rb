require "application_system_test_case"

# Every other system test leans on this: the pairing cookie one test sets must not reach the next.
class SessionResetTest < ApplicationSystemTestCase
  test "resetting the session clears the cookies and storage the last test left" do
    visit "/up"
    execute_script "document.cookie = 'left=behind'; localStorage.setItem('left', 'behind'); sessionStorage.setItem('left', 'behind')"

    Capybara.reset_sessions!
    visit "/up"

    assert_equal "", evaluate_script("document.cookie")
    assert_nil evaluate_script("localStorage.getItem('left')")
    assert_nil evaluate_script("sessionStorage.getItem('left')")
  end
end
