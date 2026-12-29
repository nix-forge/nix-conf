# Importing the whole directory would enable desktops whose defaults conflict.
{
  assertions = [
    {
      assertion = false;
      message = "Select individual desktops, such as desktop-envs-gnome or desktop-envs-hyprland, not desktop-envs.";
    }
  ];
}
