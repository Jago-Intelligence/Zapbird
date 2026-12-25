class Zapbird < Formula
  desc "Run and hot reload Flutter apps on a real phone without building them"
  homepage "https://get.zapbird.dev"
  version "0.2.1"

  on_macos do
    on_arm do
      url "https://get.zapbird.dev/cli/releases/164236f0980d/zapbird-macos-arm64"
      sha256 "164236f0980d0c156a3c545b3b70f2614556586463d6d99a71df1572fd3c2553"
    end
    on_intel do
      url "https://get.zapbird.dev/cli/releases/81e2aea117d4/zapbird-macos-x64"
      sha256 "81e2aea117d4b46e78a91956ffbea06e9f3072b070bf8bbcee7fc6652eef7f40"
    end
  end
  on_linux do
    on_intel do
      url "https://get.zapbird.dev/cli/releases/baa2e7e33859/zapbird-linux-x64"
      sha256 "baa2e7e33859085d06b0fd52236e32384d3b8dc23d572408dd70602d5e7e13a5"
    end
  end

  def install
    bin.install Dir["zapbird-*"].first => "zapbird"
  end

  def caveats
    <<~EOS
      Install the runner SDK for this computer:
        zapbird sdk install
    EOS
  end

  test do
    assert_match "zapbird", shell_output("#{bin}/zapbird --version")
  end
end
