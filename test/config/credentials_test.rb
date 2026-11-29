require "test_helper"

# Rails falls back to the root credentials file in any environment without a file of its own, so
# a root file is one every development server, test run and worktree would decrypt with whatever
# key it was given. Production's file is the only one, under a key of its own.
class CredentialsTest < ActiveSupport::TestCase
  test "leaves development and test no credentials file to decrypt" do
    assert_not Rails.application.config.credentials.content_path.exist?,
      "#{Rails.application.config.credentials.content_path.relative_path_from(Rails.root)} is readable outside production"
  end
end
