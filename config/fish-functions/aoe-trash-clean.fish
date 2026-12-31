function aoe-trash-clean --description "Remove git worktrees that aoe moved into .aoe-trash, confirming before forcing dirty or locked ones"
    set -l common_dir (git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)
    if test -z "$common_dir"
        echo "aoe-trash-clean: not inside a git repository" >&2
        return 1
    end
    set -l repo (path dirname $common_dir)

    # Parallel lists: one entry per trashed worktree.
    set -l trashed
    set -l locked_flags
    set -l lock_reasons
    set -l cur ''
    for line in (git -C $repo worktree list --porcelain)
        if string match -q 'worktree *' -- $line
            set cur (string replace 'worktree ' '' -- $line)
            if string match -q '*/.aoe-trash/*' -- $cur
                set -a trashed $cur
                set -a locked_flags 0
                set -a lock_reasons ''
            else
                set cur ''
            end
        else if test -n "$cur"; and string match -qr '^locked( |$)' -- $line
            set locked_flags[-1] 1
            set lock_reasons[-1] (string replace -r '^locked ?' '' -- $line)
        end
    end

    if test (count $trashed) -eq 0
        echo "No worktrees under .aoe-trash."
        git -C $repo worktree prune
        return 0
    end

    # aoe moves worktrees one level deeper, which breaks relative gitdir links.
    set -l existing
    for wt in $trashed
        test -d $wt; and set -a existing $wt
    end
    test (count $existing) -gt 0; and git -C $repo worktree repair $existing

    set -l removed
    set -l skipped
    set -l failed

    for i in (seq (count $trashed))
        set -l wt $trashed[$i]
        set -l locked $locked_flags[$i]
        set -l branch (git -C $wt branch --show-current 2>/dev/null)
        test -z "$branch"; and set branch "(detached)"
        echo
        set_color --bold; echo "$wt"; set_color normal
        echo "  branch: $branch"
        if test $locked = 1
            set -l reason $lock_reasons[$i]
            test -z "$reason"; and set reason "(no reason given)"
            set_color magenta; echo "  locked: $reason"; set_color normal
        end

        if not test -d $wt
            if test $locked = 1
                echo "  folder is gone, but prune skips locked worktrees"
                __aoe_trash_unlock $repo $wt
                switch $status
                    case 1
                        set -a failed $wt
                    case 2
                        set -a skipped $wt
                end
            else
                echo "  folder is gone; prune will drop the record"
            end
            continue
        end

        set -l changes (git -C $wt status --porcelain 2>&1)
        if test $status -ne 0
            set_color red; echo "  git status failed:"; set_color normal
            printf '    %s\n' $changes
            set -a failed $wt
            continue
        end

        if test (count $changes) -eq 0
            if test $locked = 1
                __aoe_trash_unlock $repo $wt
                switch $status
                    case 1
                        set -a failed $wt
                        continue
                    case 2
                        set -a skipped $wt
                        continue
                end
            end
            if git -C $repo worktree remove $wt
                set_color green; echo "  clean, removed"; set_color normal
                set -a removed $wt
            else
                set -a failed $wt
            end
            continue
        end

        set_color yellow; echo "  uncommitted changes:"; set_color normal
        git -C $wt -c color.status=always status --short | sed 's/^/    /'
        echo
        git -C $wt --no-pager diff --stat HEAD | sed 's/^/    /'

        while true
            read -l -P "  Force remove? [y]es / [N]o / [d]iff: " answer
            switch (string lower -- $answer)
                case y yes
                    if test $locked = 1
                        __aoe_trash_unlock $repo $wt
                        switch $status
                            case 1
                                set -a failed $wt
                                break
                            case 2
                                set -a skipped $wt
                                break
                        end
                    end
                    if git -C $repo worktree remove --force $wt
                        set_color green; echo "  force removed"; set_color normal
                        set -a removed $wt
                    else
                        set -a failed $wt
                    end
                    break
                case d diff
                    git -C $wt diff HEAD
                    set -l untracked (git -C $wt ls-files --others --exclude-standard)
                    if test (count $untracked) -gt 0
                        echo "untracked files (not shown in diff):"
                        printf '  %s\n' $untracked
                    end
                case '' n no
                    echo "  skipped"
                    set -a skipped $wt
                    break
                case '*'
                    echo "  answer y, n, or d"
            end
        end
    end

    git -C $repo worktree prune

    echo
    echo "removed: "(count $removed)"  skipped: "(count $skipped)"  failed: "(count $failed)
    for wt in $skipped
        echo "  skipped: $wt"
    end
    for wt in $failed
        echo "  failed:  $wt"
    end
    test (count $failed) -eq 0
end

# Ask before unlocking a locked worktree.
# Returns 0 when unlocked, 1 when `git worktree unlock` fails, 2 when declined.
function __aoe_trash_unlock --argument-names repo wt
    read -l -P "  Unlock it so it can be removed? [y/N]: " answer
    switch (string lower -- $answer)
        case y yes
            if git -C $repo worktree unlock $wt
                echo "  unlocked"
                return 0
            end
            return 1
    end
    echo "  skipped (still locked)"
    return 2
end
