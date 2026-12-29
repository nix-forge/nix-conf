# Lower every scalar leaf to mkDefault so consumers can override it without
# mkForce. Lists keep normal priority, so entries appended elsewhere still merge.
lib:
lib.mapAttrsRecursiveCond (value: !(value ? _type) && !(lib.isDerivation value)) (
  _: value: if builtins.isList value || value ? _type then value else lib.mkDefault value
)
