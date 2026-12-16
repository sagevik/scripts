#!/bin/sh
# Install .desktop entries for launchers kept in subdirectories.
#
# Layout (one directory per app; the directory name is the app id):
#   install.sh
#   claude/
#     claude.sh       launch script
#     claude.svg      icon: .svg, .png or .xpm (optional)
#     claude.desktop  custom entry (optional)
#
# An app needs <app>.sh, <app>.desktop, or both.
#
# Without <app>.desktop, an entry is generated from <app>.sh and the icon.
# Optional header lines near the top of <app>.sh override defaults:
#   # Name: Claude              (default: app id, first letter uppercased)
#   # Keywords: AI;LLM;Chat;
#
# With <app>.desktop, that file is copied (the original is untouched) and
# @DIR@ is replaced with the app directory's absolute path, e.g.:
#   Exec=@DIR@/claude.sh --some-flag
#   Icon=@DIR@/claude.svg
# If that path contains spaces or other special characters, quote it in
# Exec: Exec="@DIR@/claude.sh" --some-flag
#
# The apps directory is DIR if given, otherwise the current directory.
# Each apps directory is a separate set: entries are named
# <set>-<app>.desktop and tagged X-Launcher-Set=<set>, and the script only
# lists, overwrites or removes entries carrying its own set's tag.
# <set> is the directory's name, lowercased, with runs of other characters
# turned into "-" (e.g. "Work Apps" -> "work-apps"). To choose it yourself,
# e.g. when two apps directories have the same name, put it in a
# .launcher-set file in the apps directory.
#
# Desktop entries are read when the launcher starts, so changes to a launch
# script take effect without reinstalling. Re-run with -f after editing a
# .desktop file, adding an icon, changing a header, or moving the apps
# directory. Renaming it (or editing .launcher-set) changes the set name,
# so uninstall with -u first, then install again.
set -eu

usage() {
    cat <<EOF
Usage: ${0##*/} [-f | -i | -u | -m | -l | -h] [DIR]
Manage desktop entries for the apps in DIR (default: current directory).
  (none)  install all apps that are not installed yet
  -f      (re)install all apps
  -i      choose apps to (re)install with fzf
  -u      choose installed apps to uninstall with fzf
  -m      choose action, then apps, with fzf
  -l      list apps and their status
  -h      show this help
EOF
}

die() { printf '%s\n' "$*" >&2; exit 1; }

slug() {
    printf '%s' "$1" | tr '[:upper:]' '[:lower:]' |
        sed -e 's/[^a-z0-9]\{1,\}/-/g' -e 's/^-//' -e 's/-$//'
}

desktop_path() { printf '%s/%s%s.desktop' "$dest" "$prefix" "$1"; }

# Entry carries this set's tag.
is_ours() { [ -f "$1" ] && grep -qxF -- "$tag" "$1"; }

is_installed() { is_ours "$(desktop_path "$1")"; }

has_source() { [ -f "$root/$1/$1.sh" ] || [ -f "$root/$1/$1.desktop" ]; }

kind() { if [ -f "$root/$1/$1.desktop" ]; then echo custom; else echo generated; fi; }

# Apps available in subdirectories.
available() {
    for d in "$root"/*/; do
        [ -d "$d" ] || continue
        a=$(basename -- "$d")
        case $a in
            *[[:space:]]*) echo "skip: '$a' (whitespace in name)" >&2; continue ;;
        esac
        if has_source "$a"; then printf '%s\n' "$a"; fi
    done
}

# Apps installed by this script, including ones whose directory is gone.
installed() {
    for f in "$dest/$prefix"*.desktop; do
        is_ours "$f" || continue
        n=${f##*/}
        n=${n#"$prefix"}
        printf '%s\n' "${n%.desktop}"
    done
}

# header FILE KEY: value of a "# KEY: value" line in the first 20 lines.
header() {
    head -n 20 -- "$1" | sed -n "s/^#[[:space:]]*$2:[[:space:]]*//p" | head -n 1
}

capitalize() {
    first=$(printf '%s' "$1" | cut -c1 | tr '[:lower:]' '[:upper:]')
    printf '%s%s' "$first" "$(printf '%s' "$1" | cut -c2-)"
}

# Desktop entry string escape: backslash -> \\
str_escape() { printf '%s' "$1" | sed 's/\\/\\\\/g'; }

# Escape text for use inside a double-quoted Exec argument: ", `, $, \ get
# a backslash, backslashes are doubled again for the string escape layer,
# and % becomes %%.
dq_escape() {
    printf '%s' "$1" | sed \
        -e 's/\\/\\\\\\\\/g' \
        -e 's/["`$]/\\\\&/g' \
        -e 's/%/%%/g'
}

needs_quoting() { case $1 in *[!A-Za-z0-9/._+-]*) return 0 ;; esac; return 1; }

# Quote a path for Exec=; plain paths are left as-is.
exec_quote() {
    if needs_quoting "$1"; then printf '"%s"' "$(dq_escape "$1")"
    else printf '%s' "$1"; fi
}

# Escape a string for use as a sed replacement with | as the delimiter.
sed_repl() { printf '%s' "$1" | sed 's/[\\&|]/\\&/g'; }

# render_custom SRC DIR: copy SRC to stdout with @DIR@ substituted and the
# marker placed right after the [Desktop Entry] group header.
render_custom() {
    exec_dir=$(sed_repl "$(dq_escape "$2")")
    plain_dir=$(sed_repl "$(str_escape "$2")")
    sed -e '/^X-Launcher-[A-Za-z]*=/d' \
        -e "/^Exec=/s|@DIR@|$exec_dir|g" \
        -e "s|@DIR@|$plain_dir|g" \
        -- "$1" |
        LAUNCHER_MARKER=$marker awk '
            { print }
            $0 == "[Desktop Entry]" && !done { print ENVIRON["LAUNCHER_MARKER"]; done = 1 }
            END { if (!done) exit 1 }'
}

render_generated() {
    app=$1
    dir=$2
    script="$dir/$app.sh"

    name=$(header "$script" Name)
    [ -n "$name" ] || name=$(capitalize "$app")
    keywords=$(header "$script" Keywords)

    icon=
    for ext in svg png xpm; do
        if [ -f "$dir/$app.$ext" ]; then icon="$dir/$app.$ext"; break; fi
    done
    [ -n "$icon" ] || echo "warn: $app: no $app.svg/.png/.xpm icon" >&2

    # printf, not echo: dash's echo interprets backslashes.
    printf '%s\n' '[Desktop Entry]' "$marker" 'Type=Application' "Name=$name"
    printf 'Exec=%s\n' "$(exec_quote "$script")"
    [ -z "$icon" ] || printf 'Icon=%s\n' "$(str_escape "$icon")"
    [ -z "$keywords" ] || printf 'Keywords=%s\n' "$keywords"
}

install_app() {
    app=$1
    dir="$root/$app"
    src="$dir/$app.desktop"
    file=$(desktop_path "$app")

    if ! has_source "$app"; then
        echo "skip: $app (no $app.sh or $app.desktop)" >&2
        return 0
    fi
    if [ -e "$file" ] && ! is_ours "$file"; then
        echo "skip: $app ($file exists and does not belong to set '$setname')" >&2
        return 0
    fi

    [ ! -f "$dir/$app.sh" ] || chmod +x -- "$dir/$app.sh"
    mkdir -p -- "$dest"
    # Hidden temp name with .desktop suffix: launchers ignore it, the
    # validator accepts it.
    tmp="$dest/.$prefix$app.$$.desktop"

    if [ -f "$src" ]; then
        if ! render_custom "$src" "$dir" > "$tmp"; then
            rm -f -- "$tmp"
            echo "skip: $app ($app.desktop has no [Desktop Entry] group)" >&2
            return 0
        fi
        if needs_quoting "$dir" &&
            grep '^Exec=' "$src" | grep '@DIR@' | grep -qv '"@DIR@'; then
            echo "warn: $app: path has special characters; quote it: Exec=\"@DIR@/...\"" >&2
        fi
        if command -v desktop-file-validate >/dev/null 2>&1 &&
            ! desktop-file-validate "$tmp" >&2; then
            echo "warn: $app: validation errors (installed anyway)" >&2
        fi
        how=custom
    else
        render_generated "$app" "$dir" > "$tmp"
        how=generated
    fi

    mv -f -- "$tmp" "$file"
    echo "installed: $app ($how)"
}

uninstall_app() {
    file=$(desktop_path "$1")
    if is_ours "$file"; then
        rm -f -- "$file"
        echo "uninstalled: $1"
    else
        echo "skip: $1 (not installed from set '$setname')" >&2
    fi
}

need_fzf() { command -v fzf >/dev/null 2>&1 || die "fzf not found"; }

# pick PROMPT: multi-select from stdin lines "<app>\t<status>"; print apps.
# align: pad tab-separated columns to the widest cell in each column.
# (fzf renders tabs as 8-column tab stops, so raw tabs do not line up.)
align() {
    awk -F'\t' '
        {
            n[NR] = NF
            for (i = 1; i <= NF; i++) {
                cell[NR, i] = $i
                if (length($i) > w[i]) w[i] = length($i)
            }
        }
        END {
            for (r = 1; r <= NR; r++) {
                line = ""
                for (i = 1; i <= n[r]; i++) {
                    f = cell[r, i]
                    if (i < n[r]) f = sprintf("%-" w[i] "s", f)
                    line = line (i > 1 ? "   " : "") f
                }
                print line
            }
        }'
}

# pick PROMPT HEADER: multi-select from stdin rows "<app>\t<col>..." with a
# tab-separated HEADER row; print the selected app names.
pick() {
    { printf '%s\n' "$2"; cat; } | align |
        fzf -m --prompt="$1> " --header-lines=1 \
            --header='TAB: select, ENTER: confirm' |
        awk '{ print $1 }'
}

status_lines() {
    available | while IFS= read -r a; do
        if is_installed "$a"; then s=installed; else s="not installed"; fi
        printf '%s\t%s\t%s\n' "$a" "$s" "$(kind "$a")"
    done
}

installed_lines() {
    installed | while IFS= read -r a; do
        if has_source "$a"; then s=installed; else s="source missing"; fi
        printf '%s\t%s\n' "$a" "$s"
    done
}

pick_install() {
    need_fzf
    lines=$(status_lines)
    [ -n "$lines" ] || die "no apps found under $root"
    sel=$(printf '%s\n' "$lines" | pick install 'APP	STATUS	ENTRY') || true
    [ -n "$sel" ] || exit 0
    printf '%s\n' "$sel" | while IFS= read -r a; do install_app "$a"; done
}

pick_uninstall() {
    need_fzf
    lines=$(installed_lines)
    [ -n "$lines" ] || die "nothing installed"
    sel=$(printf '%s\n' "$lines" | pick uninstall 'APP	STATUS') || true
    [ -n "$sel" ] || exit 0
    printf '%s\n' "$sel" | while IFS= read -r a; do uninstall_app "$a"; done
}

mode=missing
while getopts fiumlh opt; do
    case $opt in
        f) mode=all ;;
        i) mode=pick-install ;;
        u) mode=pick-uninstall ;;
        m) mode=menu ;;
        l) mode=list ;;
        h) usage; exit 0 ;;
        *) usage >&2; exit 2 ;;
    esac
done
shift $((OPTIND - 1))
[ $# -le 1 ] || { usage >&2; exit 2; }

root=$(cd -- "${1:-.}" && pwd -P) || die "not a directory: ${1:-.}"
dest="${XDG_DATA_HOME:-$HOME/.local/share}/applications"

setname=
[ ! -f "$root/.launcher-set" ] || setname=$(slug "$(head -n 1 -- "$root/.launcher-set")")
[ -n "$setname" ] || setname=$(slug "$(basename -- "$root")")
[ -n "$setname" ] || die "cannot derive a set name from $root; create $root/.launcher-set"

prefix="$setname-"
tag="X-Launcher-Set=$setname"
# Two lines, added to every installed entry.
marker="$tag
X-Launcher-Root=$root"

if [ "$mode" = menu ]; then
    need_fzf
    action=$(printf 'install\nuninstall\n' | fzf --prompt='action> ') || exit 0
    mode=pick-$action
fi

case $mode in
    missing)
        apps=$(available)
        [ -n "$apps" ] || die "no apps found under $root"
        printf '%s\n' "$apps" | while IFS= read -r a; do
            if is_installed "$a"; then
                echo "skip: $a (already installed, use -f to reinstall)"
            else
                install_app "$a"
            fi
        done
        ;;
    all)
        apps=$(available)
        [ -n "$apps" ] || die "no apps found under $root"
        printf '%s\n' "$apps" | while IFS= read -r a; do install_app "$a"; done
        ;;
    pick-install) pick_install ;;
    pick-uninstall) pick_uninstall ;;
    list)
        printf 'set: %s  (%s)\n\n' "$setname" "$root"
        {
            printf 'APP\tSTATUS\tENTRY\n'
            status_lines
            installed_lines | while IFS='	' read -r a s; do
                [ "$s" = installed ] || printf '%s\t%s\t\n' "$a" "$s"
            done
        } | align
        ;;
esac
