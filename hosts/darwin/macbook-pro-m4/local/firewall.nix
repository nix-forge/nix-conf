{
  # This host uses SSH for remote management.
  security.sharing = {
    disableScreenSharing = true;
    removePublicShare = true;
  };

  networking.applicationFirewall.blockedApplications = [
    "/usr/bin/ssh"
    "/usr/bin/openssl"
    "/usr/bin/python3"
    "/usr/bin/ruby"
    "/usr/sbin/smbd"
  ];
}
