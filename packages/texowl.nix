# TexOwl: offline LaTeX editor (Overleaf alternative), packaged from its release AppImage.
# https://github.com/MatilyLabs/TexOwl
# To update: bump `version`, then set `hash` to the new AppImage's sha256 (nix store prefetch-file <url>).
{ pkgs, ... }:

let
  pname = "texowl";
  version = "1.0.3";

  src = pkgs.fetchurl {
    url = "https://github.com/MatilyLabs/TexOwl/releases/download/v${version}/TexOwl-Linux.AppImage";
    hash = "sha256-r2I3Lo/Ky1zfhVulcyXBg/0Bz9f2Sq3kLuCS4wtzoYs=";
  };

  contents = pkgs.appimageTools.extract { inherit pname version src; };
in
pkgs.appimageTools.wrapType2 {
  inherit pname version src;

  # TexOwl compiles on your own machine, so put a TeX distribution on its PATH.
  # Full TeX Live (like Overleaf) so documents don't fail on missing .sty files.
  extraPkgs = pkgs: [ pkgs.texliveFull ];

  extraInstallCommands = ''
    # Install the AppImage's desktop entry and icons so launchers can find TexOwl.
    desktop=$(find ${contents} -maxdepth 1 -name '*.desktop' | head -n 1)
    if [ -n "$desktop" ]; then
      install -Dm444 "$desktop" $out/share/applications/${pname}.desktop
      substituteInPlace $out/share/applications/${pname}.desktop \
        --replace-quiet 'Exec=AppRun' 'Exec=${pname}'
      sed -i -E 's|^Exec=[^ ]+|Exec=${pname}|' $out/share/applications/${pname}.desktop
    fi
    if [ -d ${contents}/usr/share/icons ]; then
      cp -r ${contents}/usr/share/icons $out/share/
    fi
  '';
}
