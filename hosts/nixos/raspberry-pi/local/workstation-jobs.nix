{ config, ... }: {
  # Finite service jobs survive logout; their user slice remains bounded.
  users.users.${config.system.primaryUser}.linger = true;
}
