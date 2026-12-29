{ pkgs, ... }:
let
  asusProfiles = pkgs.fetchzip {
    url = "https://dlcdnets.asus.com/pub/ASUS/LCD%20Monitors/PG32UCWM/ASUS_PG32UCWM_WHQL_Driver.zip";
    hash = "sha256-vZNXWddmmqzoOsLYhBCtvR2e/gYL2VkOBgooq+IoPTQ=";
  };
  profileDirectory = "${asusProfiles}/1338931a-0a0e-443c-88d9-1eb2f4016247";
in
{
  home.file = {
    "Library/ColorSync/Profiles/ASUS_Display_sRGB.icm".source =
      "${profileDirectory}/ASUS_Display_sRGB.icm";
    "Library/ColorSync/Profiles/ASUS_Display_DisplayP3.icm".source =
      "${profileDirectory}/ASUS_Display_DisplayP3.icm";
  };
}
