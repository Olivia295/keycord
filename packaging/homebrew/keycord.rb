# Homebrew cask template. scripts/release.sh fills in the version, checksum and repository
# and writes the result to dist/keycord.rb. Publish it in your own tap first
# (github.com/<owner>/homebrew-tap, Casks/keycord.rb): `brew install <owner>/tap/keycord`.
cask "keycord" do
  version "@VERSION@"
  sha256 "@SHA256@"

  url "https://github.com/@REPO@/releases/download/v#{version}/Keycord-#{version}.dmg"
  name "Keycord"
  desc "Menu bar statistics for every keyboard, mouse and trackpad"
  homepage "https://github.com/@REPO@"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: ">= :sonoma"

  app "Keycord.app"

  uninstall quit: "app.keycord.Keycord"

  zap trash: [
    "~/Library/Application Support/Keycord",
    "~/Library/Preferences/app.keycord.Keycord.plist",
  ]
end
