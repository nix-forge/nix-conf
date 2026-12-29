# Importing the whole directory would enable several login managers at once.
{
  assertions = [
    {
      assertion = false;
      message = "Select one login manager, such as display-managers-gdm or display-managers-sddm, not display-managers.";
    }
  ];
}
