{ config, lib, ... }:
let
  inherit (lib) mkOption types;
  rules = config.networking.firewall.sourceScopedRules;
  firewall = config.networking.firewall;

  nftSet =
    items:
    if builtins.length items == 1 then
      builtins.head items
    else
      "{ ${lib.concatStringsSep ", " items} }";
  portRange = port: {
    from = port;
    to = port;
  };
  rangesOf = protocol: rule: map portRange rule."${protocol}Ports" ++ rule."${protocol}PortRanges";
  renderRange =
    range:
    if range.from == range.to then
      toString range.from
    else
      "${toString range.from}-${toString range.to}";

  renderRule =
    rule:
    let
      interfaces =
        lib.optionalString (rule.interfaces != [ ])
          "iifname ${nftSet (map (name: "\"${name}\"") rule.interfaces)} ";
      families = lib.partition (lib.hasInfix ":") rule.sources;
      renderFamily =
        family: sources:
        lib.optionals (sources != [ ]) (
          lib.concatMap
            (
              protocol:
              let
                ports = map renderRange (rangesOf protocol rule);
              in
              lib.optional (ports != [ ])
                "${interfaces}${family} saddr ${nftSet sources} ${protocol} dport ${nftSet ports} accept comment \"${rule.comment}\""
            )
            [
              "tcp"
              "udp"
            ]
        );
    in
    renderFamily "ip" families.wrong ++ renderFamily "ip6" families.right;

  # A scoped port must not also be open to every source, which would make the
  # source list meaningless.
  openedGlobally =
    protocol: rule:
    let
      optionSets = [
        firewall
      ]
      ++ lib.attrValues (
        if rule.interfaces == [ ] then
          firewall.interfaces
        else
          lib.filterAttrs (name: _: lib.elem name rule.interfaces) firewall.interfaces
      );
      open = lib.concatMap (
        set:
        map portRange set."allowed${lib.toUpper protocol}Ports"
        ++ set."allowed${lib.toUpper protocol}PortRanges"
      ) optionSets;
    in
    lib.any (scoped: lib.any (other: scoped.from <= other.to && other.from <= scoped.to) open) (
      rangesOf protocol rule
    );

  portOption =
    protocol:
    mkOption {
      type = types.listOf types.port;
      default = [ ];
      description = "${lib.toUpper protocol} destination ports to accept.";
    };
  rangeOption =
    protocol:
    mkOption {
      type = types.listOf (
        types.submodule {
          options = {
            from = mkOption {
              type = types.port;
              description = "First port of the range.";
            };
            to = mkOption {
              type = types.port;
              description = "Last port of the range.";
            };
          };
        }
      );
      default = [ ];
      description = "${lib.toUpper protocol} destination port ranges to accept.";
    };
in
{
  options.networking.firewall.sourceScopedRules = mkOption {
    default = { };
    description = ''
      Inbound ports accepted only from the listed source networks. These ports
      must stay out of the global and per-interface allowed port lists.
    '';
    example = lib.literalExpression ''
      {
        ssh = {
          interfaces = [ "eth0" ];
          sources = [ "192.0.2.0/24" "fc00::/7" ];
          tcpPorts = [ 22 ];
        };
      }
    '';
    type = types.attrsOf (
      types.submodule (
        { name, ... }: {
          options = {
            interfaces = mkOption {
              type = types.listOf types.str;
              default = [ ];
              description = "Ingress interfaces. An empty list matches every interface.";
            };
            sources = mkOption {
              type = types.nonEmptyListOf types.str;
              description = "IPv4 or IPv6 source addresses and CIDRs.";
            };
            tcpPorts = portOption "tcp";
            udpPorts = portOption "udp";
            tcpPortRanges = rangeOption "tcp";
            udpPortRanges = rangeOption "udp";
            comment = mkOption {
              type = types.strMatching "[^\"\n]*";
              default = name;
              defaultText = lib.literalMD "the attribute name";
              description = "nftables rule comment.";
            };
          };
        }
      )
    );
  };

  config = lib.mkIf (rules != { }) {
    assertions = [
      {
        assertion = firewall.enable && config.networking.nftables.enable;
        message = "networking.firewall.sourceScopedRules needs the NixOS firewall with networking.nftables.enable.";
      }
    ]
    ++ lib.mapAttrsToList (name: rule: {
      assertion = !openedGlobally "tcp" rule && !openedGlobally "udp" rule;
      message = "networking.firewall.sourceScopedRules.${name} covers a port that is also allowed from every source.";
    }) rules;

    networking.firewall.extraInputRules = lib.mkAfter (
      lib.concatLines (lib.concatMap renderRule (lib.attrValues rules))
    );
  };
}
