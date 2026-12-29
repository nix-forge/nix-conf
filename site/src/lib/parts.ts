/** The modules on the sprue of the landing page. `svg` is drawn on a 64 by 64 grid. */
export type Part = {
  name: string;
  label: string;
  platforms: string;
  summary: string;
  code: string;
  /** Solid shapes, thick lines, and lines cut out of the shapes. */
  svg: { fill?: string; line?: string; cut?: string; cutWidth?: number };
};

const ring = (x: number, y: number, r: number) =>
  `M${x - r} ${y}a${r} ${r} 0 1 0 ${2 * r} 0a${r} ${r} 0 1 0 ${-2 * r} 0z`;

export const parts: Part[] = [
  {
    name: "dev-git",
    label: "Git",
    platforms: "Linux and macOS",
    summary:
      "Git with readable diffs, rebase by default, and credentials in the system keyring.",
    code: `modules = [
  nix-conf.homeModules.dev-git
];`,
    svg: {
      fill: ring(17, 13, 9) + ring(17, 51, 9) + ring(47, 21, 9),
      line: "M17 13V51M47 21V25Q47 37 32 37H17",
      cut: "M17 13h.01M17 51h.01M47 21h.01",
      cutWidth: 7,
    },
  },
  {
    name: "shells-starship",
    label: "Prompt",
    platforms: "Linux and macOS",
    summary:
      "A prompt with Git state, exit codes and slow commands, and little else.",
    code: `modules = [
  nix-conf.homeModules.shells-starship
];`,
    svg: {
      fill: "M12 9H52a7 7 0 0 1 7 7V48a7 7 0 0 1-7 7H12a7 7 0 0 1-7-7V16a7 7 0 0 1 7-7z",
      cut: "M17 23L27 32L17 41M34 42H47",
    },
  },
  {
    name: "desktop-dictation",
    label: "Dictation",
    platforms: "Linux and macOS",
    summary: "Speech to text in any app. The model runs on your machine.",
    code: `modules = [
  nix-conf.homeModules.desktop-dictation
  { programs.voiceDictation.enable = true; }
];`,
    svg: {
      fill: "M32 4a10 10 0 0 1 10 10V29a10 10 0 0 1-20 0V14a10 10 0 0 1 10-10z",
      line: "M13 28a19 19 0 0 0 38 0M32 47V58M20 58H44",
    },
  },
  {
    name: "security-pam",
    label: "Touch ID",
    platforms: "macOS",
    summary: "Touch ID for sudo, with the password as the fallback.",
    code: `modules = [
  nix-conf.darwinModules.security-pam
  { system.primaryUser = "alice"; }
];`,
    svg: {
      line: "M10 40V29a22 22 0 0 1 44 0V38M21 52V29a11 11 0 0 1 22 0V49M32 29V58",
    },
  },
  {
    name: "system-activation-safety",
    label: "Rebuild guard",
    platforms: "NixOS",
    summary:
      "Shows what a rebuild changes, and refuses the configuration of another machine.",
    code: `modules = [
  nix-conf.nixosModules.system-activation-safety
  { system.activationSafety.enable = true; }
];`,
    svg: {
      fill: "M32 3L57 12V30C57 45 47 55 32 61C17 55 7 45 7 30V12Z",
      cut: "M20 31L29 40L45 23",
    },
  },
  {
    name: "network-scoped-ingress",
    label: "Scoped ports",
    platforms: "NixOS",
    summary:
      "Opens a port to the networks you list. The build fails if it is also open to everyone.",
    code: `modules = [
  nix-conf.nixosModules.network-scoped-ingress
  {
    networking.nftables.enable = true;
    networking.firewall.sourceScopedRules.jellyfin =
      { sources = [ "192.168.1.0/24" ]; tcpPorts = [ 8096 ]; };
  }
];`,
    svg: {
      fill: "M5 10H59V56H41V40a9 9 0 0 0-18 0V56H5z",
      cut: "M5 25H59M20 10V25M44 10V25M5 41H18M46 41H59M12 25V41M52 25V41M32 25V31",
      cutWidth: 3,
    },
  },
  {
    name: "services-ssh-post-quantum",
    label: "Post-quantum SSH",
    platforms: "NixOS",
    summary:
      "A second SSH server on its own port that accepts only post-quantum keys.",
    code: `modules = [
  nix-conf.nixosModules.services-ssh-post-quantum
  {
    services.sshPostQuantum = { enable = true; port = 2222; };
    services.sshPostQuantum.authorizedKeys.alice = [ "<public key>" ];
  }
];`,
    svg: {
      fill: ring(32, 19, 15),
      line: "M32 30V59M32 46H44M32 58H42",
      cut: "M32 17h.01",
      cutWidth: 11,
    },
  },
  {
    name: "hardware-zram",
    label: "Memory swap",
    platforms: "NixOS",
    summary: "Compressed swap in memory, before anything reaches the disk.",
    code: `modules = [
  nix-conf.nixosModules.hardware-zram
];`,
    svg: {
      fill: "M15 12H49a4 4 0 0 1 4 4V48a4 4 0 0 1-4 4H15a4 4 0 0 1-4-4V16a4 4 0 0 1 4-4z",
      line: "M20 5V59M32 5V59M44 5V59M4 22H60M4 42H60",
      cut: "M24 26L32 32L40 26M24 38H40",
      cutWidth: 5,
    },
  },
];
