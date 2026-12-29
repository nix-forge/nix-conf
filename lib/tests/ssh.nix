{ lib, myLib }:
let
  policy = myLib.ssh.postQuantum;
  # Return the text that would be written, so the pinned entry is visible.
  written.writeText = _: text: text;
  configFor =
    target:
    policy.clientConfig {
      pkgs = written;
      name = "example";
      identityFile = "~/.ssh/id_example";
      target = {
        address = "192.0.2.10";
        hostKeyFile = ./fixtures/ssh/host.pub;
      }
      // target;
    };
  line =
    prefix: config: lib.findFirst (lib.hasPrefix prefix) null (lib.splitString "\n" (configFor config));
  pinned = config: {
    alias = line "HostKeyAlias " config;
    knownHost = line "UserKnownHostsFile " config;
  };
in
{
  testDefaultPortPinsAddress = {
    expr = pinned { port = 22; };
    expected = {
      alias = null;
      knownHost = "UserKnownHostsFile 192.0.2.10 ssh-mldsa-87 AAAAfixture";
    };
  };
  testOtherPortPinsBracketedAddress = {
    expr = pinned { port = 2222; };
    expected = {
      alias = null;
      knownHost = "UserKnownHostsFile [192.0.2.10]:2222 ssh-mldsa-87 AAAAfixture";
    };
  };
  testAliasReplacesAddress = {
    expr = pinned {
      port = 2222;
      hostKeyAlias = "pi.example";
    };
    expected = {
      alias = "HostKeyAlias pi.example";
      knownHost = "UserKnownHostsFile pi.example ssh-mldsa-87 AAAAfixture";
    };
  };
  testHostKeyCommandQuotesPath = {
    expr = policy.generateHostKey {
      type = "derivation";
      outPath = "/ssh";
    } "/etc/ssh/host key";
    expected = "/ssh/bin/ssh-keygen -q -t mldsa -b 87 -N \"\" -f '/etc/ssh/host key'";
  };
}
