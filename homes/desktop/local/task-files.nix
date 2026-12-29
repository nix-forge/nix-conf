# Tell every coding agent where task folders belong. The desktop's storage
# module clears that directory by age.
{ osConfig, ... }:
let
  inherit (osConfig.hardware.storage.encryptedRoot.capacity) tasks;
  inherit (osConfig.site.host) workMount;
  context = ''
    # Task folders on this computer

    Put temporary work for a task, such as clones, build output, research notes
    and logs, in one folder per task:
    `${tasks.directory}/PROJECT-TOPIC-YYYYMMDD`. Do not create task folders in
    `~/Developer`, `~/.local/state` or `${workMount}/projects`. Small files can
    stay in a scratch directory that your tool gives you, and Git worktrees stay
    where your tool or the project puts them.

    - The folder is not backed up. Commit results that must last to their
      project, or tell the user where they are, before you finish.
    - A folder without a new or changed file loses its rebuildable files after
      ${toString tasks.sweepDays} days and is retired after ${toString tasks.retireDays} days.
    - Do not run a service from a task folder. If something must rely on one,
      create `.keep-task` at its top and tell the user why.
    - `desktop-tasks` lists what was cleaned up and what comes next.
  '';
in
{
  programs = {
    claude-code = { inherit context; };
    codex = { inherit context; };
    opencode = { inherit context; };
  };
}
