function git-identity-setup --description "Write ~/.config/git/identity.gitconfig: the git name, email and signing key kept out of the dotfiles repo"
    set -l file ~/.config/git/identity.gitconfig
    if test -f $file; and not contains -- --force $argv
        echo "git-identity-setup: $file exists; pass --force to rewrite it" >&2
        return 0
    end

    read -P "Name for commits: " -l name
    read -P "Email for commits: " -l email
    if test -z "$name"; or test -z "$email"
        echo "git-identity-setup: name and email are both required; nothing written" >&2
        return 1
    end

    # Offer the public keys the ssh-agent holds, so the key is picked, not pasted.
    set -l keys (ssh-add -L 2>/dev/null)
    set -l key ''
    if test (count $keys) -gt 0
        for i in (seq (count $keys))
            printf '%d) %s\n' $i (string shorten -m 90 -- $keys[$i])
        end
        read -P "Signing key number (blank to turn commit signing off): " -l pick
        if string match -qr '^[0-9]+$' -- $pick; and test $pick -ge 1; and test $pick -le (count $keys)
            # Keep the key type and body; drop the agent's trailing comment.
            set key (string split ' ' -- $keys[$pick])[1..2]
            set key (string join ' ' -- $key)
        end
    else
        echo "git-identity-setup: no keys in the ssh-agent; commit signing turned off" >&2
    end

    mkdir -p (path dirname $file)
    rm -f $file
    git config -f $file user.name "$name"
    git config -f $file user.email "$email"
    if test -n "$key"
        git config -f $file user.signingkey "$key"
    else
        git config -f $file commit.gpgsign false
    end
    chmod 600 $file
    echo "Wrote $file"
end
