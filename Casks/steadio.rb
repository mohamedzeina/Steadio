# Steadio's own Homebrew tap. Homebrew's main cask list only takes
# notarized apps, and Steadio isn't (S-70), so it's installed from here:
#
#   brew tap mohamedzeina/steadio https://github.com/mohamedzeina/Steadio
#   brew install --cask steadio
#
# scripts/release.sh updates the version and checksum for each release.
cask "steadio" do
  version "0.2.2"
  sha256 "9e32767c93d143dd2df2cfe2558f2565dfd014bd91ca931fe8462f739bd9f66c"

  url "https://github.com/mohamedzeina/Steadio/releases/download/v#{version}/Steadio-#{version}.dmg"
  name "Steadio"
  desc "Menu bar app that keeps your audio devices where you want them"
  homepage "https://github.com/mohamedzeina/Steadio"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: :sonoma

  app "Steadio.app"

  uninstall quit: "io.github.mohamedzeina.steadio"

  zap trash: "~/Library/Application Support/Steadio"

  caveats <<~EOS
    Steadio isn't notarized, so macOS blocks it the first time. Open it once,
    click Done, then allow it in System Settings → Privacy & Security →
    Open Anyway. You only do this once.
  EOS
end
