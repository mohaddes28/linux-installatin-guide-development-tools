# Enhanced Jonathan Oh My Zsh Theme
# Layout:
#   Line 1 (highlighted): ┌─ user@host:tty ───...─── (CPU:% MEM:%(MB) Rem:MB) ─┐
#   Line 2:               ├─ (git branch + status) ──...── (PHP/Laravel/Node/Lerd/...) ─┤
#   Line 3:               ├─ (~/current/dir) ─────...───── (dd/mm/YYYY HH:MM:SS) ─┘
#   Line 4:               └─ (#history · ⏱ exec_time)──>

zmodload zsh/datetime
zmodload zsh/mathfunc

# Count CPU cores once at load time (pure zsh)
typeset -g _PR_CPU_CORES=0
if [[ -r /proc/cpuinfo ]]; then
  typeset -g _pr_cpu_line
  while read -r _pr_cpu_line; do
    [[ "$_pr_cpu_line" == processor* ]] && (( _PR_CPU_CORES++ ))
  done < /proc/cpuinfo
  unset _pr_cpu_line
fi
(( _PR_CPU_CORES < 1 )) && _PR_CPU_CORES=1

typeset -g _PR_PREV_CPU_TOTAL=""
typeset -g _PR_PREV_CPU_IDLE=""
typeset -g _PR_CPU_PCT=0
typeset -g _PR_CMD_START=""
typeset -g _PR_CMD_RUNNING=0
typeset -g _PR_EXEC_TIME="0ms"
typeset -g _PR_EXEC_COLOR=""
typeset -g _PR_SYS_PLAIN=""
typeset -g _PR_SYS_COLOR=""
typeset -g _PR_DEV_COLOR=""
typeset -g _PR_DEV_PLAIN=""
typeset -g _PR_LAST_PWD=""
typeset -g _PR_CACHED_LARAVEL=""
typeset -g _PR_CACHED_LOCK_MTIME=""
typeset -g _PR_TERMWIDTH=80
typeset -g _PR_FILL1=""
typeset -g _PR_FILL3=""
typeset -g _PR_LINE3=""

function _pr_repeat_hbar {
  local count=${1:-1}
  (( count < 1 )) && count=1
  if [[ "${langinfo[CODESET]}" = UTF-8 ]]; then
    printf '%*s' "$count" '' | tr ' ' '─'
  else
    printf "${PR_SHIFT_IN}%*s${PR_SHIFT_OUT}" "$count" '' | tr ' ' "${altchar[q]:--}"
  fi
}

function _pr_repeat_hbar_fast {
  local count=${1:-1}
  (( count < 1 )) && count=1
  local bar=""
  if [[ "${langinfo[CODESET]}" = UTF-8 ]]; then
    bar="${(l:${count}::─:)}"
  else
    bar="${PR_SHIFT_IN}${(l:${count}::${altchar[q]:--}:)}${PR_SHIFT_OUT}"
  fi
  echo -n "$bar"
}

function _pr_visible_len {
  setopt local_options extended_glob
  local exp="${(%)1}"
  local esc=$'\e'
  exp="${exp//${esc}\[[0-9;]#m/}"
  echo -n "${#exp}"
}

function _pr_format_duration {
  local elapsed=$1
  if (( elapsed < 1.0 )); then
    local ms=$(( int(elapsed * 1000 + 0.5) ))
    _PR_EXEC_TIME="${ms}ms"
    _PR_EXEC_COLOR="$PR_GREEN"
  elif (( elapsed < 60.0 )); then
    _PR_EXEC_TIME="$(printf '%.2fs' "$elapsed")"
    if (( elapsed < 5.0 )); then
      _PR_EXEC_COLOR="$PR_YELLOW"
    else
      _PR_EXEC_COLOR="$PR_RED"
    fi
  elif (( elapsed < 3600.0 )); then
    local total_s=$(( int(elapsed + 0.5) ))
    local mins=$(( total_s / 60 ))
    local secs=$(( total_s % 60 ))
    _PR_EXEC_TIME="${mins}m${secs}s"
    _PR_EXEC_COLOR="$PR_RED"
  else
    local total_s=$(( int(elapsed + 0.5) ))
    local hrs=$(( total_s / 3600 ))
    local mins=$(( (total_s % 3600) / 60 ))
    local secs=$(( total_s % 60 ))
    _PR_EXEC_TIME="${hrs}h${mins}m${secs}s"
    _PR_EXEC_COLOR="$PR_RED"
  fi
}

function _pr_update_sys_stats {
  local mode=${1:-0}
  local cpu_pct=$_PR_CPU_PCT

  if [[ -r /proc/stat ]]; then
    local -a cpu_f
    read -rA cpu_f < /proc/stat
    if [[ "${cpu_f[1]}" == "cpu" ]]; then
      local total=$(( cpu_f[2] + cpu_f[3] + cpu_f[4] + cpu_f[5] + cpu_f[6] + cpu_f[7] + cpu_f[8] + cpu_f[9] ))
      local idle=$(( cpu_f[5] + cpu_f[6] ))
      if [[ -n "$_PR_PREV_CPU_TOTAL" ]]; then
        local d_total=$(( total - _PR_PREV_CPU_TOTAL ))
        local d_idle=$(( idle - _PR_PREV_CPU_IDLE ))
        if (( d_total > 0 )); then
          cpu_pct=$(( ((d_total - d_idle) * 100 + d_total / 2) / d_total ))
          (( cpu_pct < 0 )) && cpu_pct=0
          (( cpu_pct > 100 )) && cpu_pct=100
        fi
      elif [[ -r /proc/loadavg ]]; then
        local load1 rest_avg
        read -r load1 rest_avg < /proc/loadavg
        cpu_pct=$(( int(load1 * 100.0 / _PR_CPU_CORES + 0.5) ))
        (( cpu_pct < 0 )) && cpu_pct=0
        (( cpu_pct > 100 )) && cpu_pct=100
      fi
      _PR_PREV_CPU_TOTAL=$total
      _PR_PREV_CPU_IDLE=$idle
      _PR_CPU_PCT=$cpu_pct
    fi
  fi

  local mem_total=0 mem_avail=0 key val rest_mem
  if [[ -r /proc/meminfo ]]; then
    while read -r key val rest_mem; do
      case "$key" in
        MemTotal:) mem_total=$val ;;
        MemAvailable:) mem_avail=$val ;;
      esac
      (( mem_total && mem_avail )) && break
    done < /proc/meminfo
  fi

  local mem_used_mb=0 mem_avail_mb=0 mem_pct=0
  if (( mem_total > 0 )); then
    local mem_used_kb=$(( mem_total - mem_avail ))
    mem_used_mb=$(( (mem_used_kb + 512) / 1024 ))
    mem_avail_mb=$(( (mem_avail + 512) / 1024 ))
    mem_pct=$(( (mem_used_kb * 100 + mem_total / 2) / mem_total ))
  fi

  local cpu_c="%{"$'\e[1;92m'"%}"
  if (( cpu_pct >= 80 )); then
    cpu_c="%{"$'\e[1;91m'"%}"
  elif (( cpu_pct >= 50 )); then
    cpu_c="%{"$'\e[1;93m'"%}"
  fi

  local mem_c="%{"$'\e[1;92m'"%}"
  if (( mem_pct >= 85 )); then
    mem_c="%{"$'\e[1;91m'"%}"
  elif (( mem_pct >= 65 )); then
    mem_c="%{"$'\e[1;93m'"%}"
  fi

  local rem_c="%{"$'\e[1;96m'"%}"
  if (( mem_avail_mb < 256 )); then
    rem_c="%{"$'\e[1;91m'"%}"
  elif (( mem_avail_mb < 512 )); then
    rem_c="%{"$'\e[1;93m'"%}"
  fi

  local lbl_c="%{"$'\e[38;5;250m'"%}"
  # Escape '%' as '%%' inside _PR_SYS_COLOR because PROMPT evaluates with prompt_subst
  if (( mode == 2 )); then
    _PR_SYS_PLAIN="C:${cpu_pct}% M:${mem_pct}% R:${mem_avail_mb}MB"
    _PR_SYS_COLOR="${lbl_c}C:${cpu_c}${cpu_pct}%% ${lbl_c}M:${mem_c}${mem_pct}%% ${lbl_c}R:${rem_c}${mem_avail_mb}MB"
  elif (( mode == 1 )); then
    _PR_SYS_PLAIN="CPU:${cpu_pct}% MEM:${mem_pct}% Rem:${mem_avail_mb}MB"
    _PR_SYS_COLOR="${lbl_c}CPU:${cpu_c}${cpu_pct}%% ${lbl_c}MEM:${mem_c}${mem_pct}%% ${lbl_c}Rem:${rem_c}${mem_avail_mb}MB"
  else
    _PR_SYS_PLAIN="CPU:${cpu_pct}% MEM:${mem_pct}%(${mem_used_mb}M) Rem:${mem_avail_mb}MB"
    _PR_SYS_COLOR="${lbl_c}CPU:${cpu_c}${cpu_pct}%% ${lbl_c}MEM:${mem_c}${mem_pct}%%(${mem_used_mb}M) ${lbl_c}Rem:${rem_c}${mem_avail_mb}MB"
  fi
}

function _pr_lerd_config_val {
  local want="$1"
  local cfg="$HOME/.config/lerd/config.yaml"
  [[ -r "$cfg" ]] || return 1
  awk -v want="$want" '
    $1 == "php:" { sec="php"; next }
    $1 == "node:" { sec="node"; next }
    /^[a-zA-Z0-9_]+:/ && $1 != "php:" && $1 != "node:" { sec=""; next }
    sec == "php" && $1 == "default_version:" && want == "php" { gsub(/["'\'']/, "", $2); print $2; exit }
    sec == "node" && $1 == "default_version:" && want == "node" { gsub(/["'\'']/, "", $2); print $2; exit }
    sec == "php" && $1 == "xdebug_enabled:" { in_xd=1; next }
    sec == "php" && in_xd && /^    [a-zA-Z]/ { in_xd=0 }
    in_xd && index($1, want) { if ($2 == "true") { print "true"; exit } }
  ' "$cfg" 2>/dev/null
}

function _pr_update_dev_info {
  local -a parts
  local -a parts_plain
  local has_lerd=0
  [[ -f .lerd.yaml || -f .lerd.local.yaml ]] && has_lerd=1

  # PHP & Laravel detection (avoid invoking slow container shims)
  if [[ -f composer.json || -f artisan || -f .php-version || -f index.php || $has_lerd -eq 1 ]]; then
    local php_ver=""
    if [[ -r .php-version ]]; then
      read -r php_ver < .php-version
      php_ver="${php_ver//[[:space:]]/}"
    fi
    if [[ -z "$php_ver" && -r composer.json ]]; then
      php_ver=$(awk -F'"' '/"php"[[:space:]]*:/ { gsub(/[^0-9.]/, "", $4); print $4; exit }' composer.json 2>/dev/null)
    fi
    if [[ -z "$php_ver" ]]; then
      php_ver=$(_pr_lerd_config_val php)
    fi
    if [[ -z "$php_ver" ]]; then
      local php_bin="${commands[php]}"
      if [[ -n "$php_bin" && "$php_bin" != *"/.local/share/lerd/"* ]]; then
        php_ver=$("$php_bin" -r 'echo PHP_MAJOR_VERSION.".".PHP_MINOR_VERSION;' 2>/dev/null)
      fi
    fi

    if [[ -n "$php_ver" ]]; then
      local xd="" xd_plain=""
      local xd_key="$php_ver"
      [[ "$xd_key" == *.*.* ]] && xd_key="${xd_key%.*}"
      if [[ "$(_pr_lerd_config_val "\"${xd_key}\":")" == "true" ]]; then
        xd="${PR_YELLOW}[xdebug]${PR_NO_COLOUR}"
        xd_plain="[xdebug]"
      fi
      parts+=("${PR_MAGENTA}PHP ${php_ver//\%/%%}${xd}")
      parts_plain+=("PHP ${php_ver}${xd_plain}")
    fi

    if [[ -f artisan ]]; then
      local lv_ver=""
      if [[ -r composer.lock ]]; then
        local lock_mtime
        lock_mtime=$(stat -c %Y composer.lock 2>/dev/null)
        if [[ "$PWD" != "$_PR_LAST_PWD" || "$lock_mtime" != "$_PR_CACHED_LOCK_MTIME" ]]; then
          _PR_CACHED_LARAVEL=$(awk '/"name":[[:space:]]*"laravel\/framework"/{f=1} f && /"version":/{gsub(/.*"version":[[:space:]]*"v?|".*/, ""); print; exit}' composer.lock 2>/dev/null)
          _PR_CACHED_LOCK_MTIME="$lock_mtime"
        fi
        lv_ver="$_PR_CACHED_LARAVEL"
      fi
      if [[ -n "$lv_ver" ]]; then
        parts+=("${PR_RED}Laravel ${lv_ver//\%/%%}")
        parts_plain+=("Laravel ${lv_ver}")
      else
        parts+=("${PR_RED}Laravel")
        parts_plain+=("Laravel")
      fi
    fi

    if [[ -f composer.json && ! -d vendor ]]; then
      parts+=("${PR_RED}!vendor")
      parts_plain+=("!vendor")
    fi
  fi

  # Node & Frontend detection
  if [[ -f package.json || -f .node-version || -f .nvmrc ]]; then
    local node_ver=""
    if [[ -r .node-version ]]; then
      read -r node_ver < .node-version
      node_ver="${node_ver//[[:space:]]/}"
    elif [[ -r .nvmrc ]]; then
      read -r node_ver < .nvmrc
      node_ver="${node_ver//[[:space:]]/}"
    fi
    if [[ -z "$node_ver" ]]; then
      node_ver=$(_pr_lerd_config_val node)
    fi
    if [[ -z "$node_ver" ]]; then
      local node_bin="${commands[node]}"
      if [[ -n "$node_bin" && "$node_bin" != *"/.local/share/lerd/"* ]]; then
        node_ver=$("$node_bin" -v 2>/dev/null)
      fi
    fi

    local pkg_mgr=""
    if [[ -f bun.lockb || -f bun.lock ]]; then
      pkg_mgr="bun"
    elif [[ -f pnpm-lock.yaml ]]; then
      pkg_mgr="pnpm"
    elif [[ -f yarn.lock ]]; then
      pkg_mgr="yarn"
    elif [[ -f package-lock.json ]]; then
      pkg_mgr="npm"
    fi

    local node_label="" node_plain=""
    if [[ -n "$node_ver" ]]; then
      node_ver="${node_ver#v}"
      node_label="Node ${node_ver//\%/%%}"
      node_plain="Node ${node_ver}"
    elif [[ -f package.json ]]; then
      node_label="Node"
      node_plain="Node"
    fi
    if [[ -n "$pkg_mgr" && -n "$node_label" ]]; then
      node_label="${node_label}/${pkg_mgr}"
      node_plain="${node_plain}/${pkg_mgr}"
    fi
    if [[ -f vite.config.js || -f vite.config.ts || -f vite.config.mjs ]]; then
      node_label="${node_label}+vite"
      node_plain="${node_plain}+vite"
    fi
    if [[ -n "$node_label" ]]; then
      parts+=("${PR_GREEN}${node_label}")
      parts_plain+=("${node_plain}")
    fi

    if [[ -f package.json && ! -d node_modules ]]; then
      parts+=("${PR_RED}!node_modules")
      parts_plain+=("!node_modules")
    fi
  fi

  # Python / Ruby / Go / Rust
  local venv_info="$(virtualenv_prompt_info)"
  local conda_info="$(conda_prompt_info)"
  local ruby_info="$(ruby_prompt_info)"
  if [[ -n "$venv_info" ]]; then
    local vp="${venv_info## }"
    parts+=("${PR_LIGHT_BLUE}${vp//\%/%%}")
    parts_plain+=("$vp")
  fi
  if [[ -n "$conda_info" ]]; then
    local cp="${conda_info## }"
    parts+=("${PR_LIGHT_BLUE}${cp//\%/%%}")
    parts_plain+=("$cp")
  fi
  if [[ -n "$ruby_info" ]]; then
    local rp="${ruby_info## }"
    parts+=("${PR_RED}${rp//\%/%%}")
    parts_plain+=("$rp")
  fi
  if [[ -z "$venv_info" && -z "$conda_info" && ( -f pyproject.toml || -f requirements.txt ) ]]; then
    parts+=("${PR_LIGHT_BLUE}Python")
    parts_plain+=("Python")
  fi
  if [[ -f go.mod ]]; then
    parts+=("${PR_CYAN}Go")
    parts_plain+=("Go")
  fi
  if [[ -f Cargo.toml ]]; then
    parts+=("${PR_YELLOW}Rust")
    parts_plain+=("Rust")
  fi

  # Environment / Lerd / Container / SSH
  if (( has_lerd )); then
    parts+=("${PR_CYAN}lerd")
    parts_plain+=("lerd")
  fi
  if [[ -f Dockerfile || -f Containerfile || -f Containerfile.lerd || -f compose.yaml || -f docker-compose.yml ]]; then
    parts+=("${PR_LIGHT_BLUE}container")
    parts_plain+=("container")
  fi
  if [[ -n "$SSH_CONNECTION" ]]; then
    parts+=("${PR_YELLOW}SSH")
    parts_plain+=("SSH")
  fi

  _PR_LAST_PWD="$PWD"

  if (( ${#parts} > 0 )); then
    _PR_DEV_COLOR="${(j: · :)parts}"
    _PR_DEV_PLAIN="${(j: · :)parts_plain}"
  else
    _PR_DEV_COLOR=""
    _PR_DEV_PLAIN=""
  fi
}

# Register Oh My Zsh async git handlers so $(_pr_render_middle) receives live updates
if (( ${+functions[_omz_register_handler]} )); then
  _omz_register_handler _omz_git_prompt_info
  _omz_register_handler _omz_git_prompt_status
fi

# Renders Line 2 (if git or dev info exists) + newline + Line 3.
# Keeping Line 3 after the newline prevents $() from stripping Line 2's trailing newline.
function _pr_render_middle {
  local g_info="$(git_prompt_info)"
  local g_stat=""
  [[ -n "$g_info" ]] && g_stat="$(git_prompt_status)"

  local has_git=0 has_dev=0
  [[ -n "$g_info" ]] && has_git=1
  [[ -n "$_PR_DEV_PLAIN" ]] && has_dev=1

  if (( has_git == 0 && has_dev == 0 )); then
    print -rn -- "$_PR_LINE3"
    return 0
  fi

  local left_seg="" left_len=0
  local right_seg="" right_len=0

  if (( has_git )); then
    local g_plain_len=$(_pr_visible_len "${g_info}${g_stat}")
    left_seg="${PR_BLUE}(${g_info}${g_stat}${PR_BLUE})${PR_NO_COLOUR}"
    left_len=$(( g_plain_len + 2 ))
  fi

  if (( has_dev )); then
    if (( has_git )); then
      right_seg="${PR_BLUE}(${_PR_DEV_COLOR}${PR_BLUE})${PR_NO_COLOUR}"
      right_len=$(( ${#_PR_DEV_PLAIN} + 2 ))
    else
      left_seg="${PR_BLUE}(${_PR_DEV_COLOR}${PR_BLUE})${PR_NO_COLOUR}"
      left_len=$(( ${#_PR_DEV_PLAIN} + 2 ))
    fi
  fi

  local overhead fill2_len fill2 line2
  if (( right_len > 0 )); then
    # "├─ " (3) + left + " " (1) + fill2 + " " (1) + right + " ─┤" (3)
    overhead=$(( 3 + left_len + 1 + 1 + right_len + 3 ))
    fill2_len=$(( _PR_TERMWIDTH - overhead ))
    (( fill2_len < 1 )) && fill2_len=1
    fill2="$(_pr_repeat_hbar_fast $fill2_len)"
    line2="${PR_CYAN}${PR_TBAR}${PR_HBAR} ${left_seg} ${PR_CYAN}${fill2} ${right_seg} ${PR_CYAN}${PR_HBAR}${PR_RTBAR}${PR_NO_COLOUR}"
  else
    # "├─ " (3) + left + " " (1) + fill2 + "─┤" (2)
    overhead=$(( 3 + left_len + 1 + 2 ))
    fill2_len=$(( _PR_TERMWIDTH - overhead ))
    (( fill2_len < 1 )) && fill2_len=1
    fill2="$(_pr_repeat_hbar_fast $fill2_len)"
    line2="${PR_CYAN}${PR_TBAR}${PR_HBAR} ${left_seg} ${PR_CYAN}${fill2}${PR_HBAR}${PR_RTBAR}${PR_NO_COLOUR}"
  fi

  print -rn -- "${line2}"$'\n'"${_PR_LINE3}"
}

function theme_precmd {
  local TERMWIDTH=$(( COLUMNS - ${ZLE_RPROMPT_INDENT:-1} ))
  _PR_TERMWIDTH=$TERMWIDTH

  if (( _PR_CMD_RUNNING )); then
    local elapsed=$(( EPOCHREALTIME - _PR_CMD_START ))
    _PR_CMD_RUNNING=0
    _pr_format_duration "$elapsed"
  else
    _PR_EXEC_TIME="0ms"
    _PR_EXEC_COLOR="$PR_GREY"
  fi

  _pr_update_dev_info

  # --- Line 1 math: "┌─ " (3) + userhost + " " (1) + fill1 + " (" (2) + sys + ") ─┐" (4) ---
  local userhost_plain="${(%):-%(!.ROOT.%n)@%m:%l}"
  local l1_fixed=$(( 10 + ${#userhost_plain} ))

  _pr_update_sys_stats 0
  if (( l1_fixed + ${#_PR_SYS_PLAIN} + 2 > TERMWIDTH )); then
    _pr_update_sys_stats 1
    if (( l1_fixed + ${#_PR_SYS_PLAIN} + 2 > TERMWIDTH )); then
      _pr_update_sys_stats 2
    fi
  fi

  local fill1_len=$(( TERMWIDTH - l1_fixed - ${#_PR_SYS_PLAIN} ))
  (( fill1_len < 1 )) && fill1_len=1
  _PR_FILL1="$(_pr_repeat_hbar_fast $fill1_len)"

  # --- Line 3 math: "├─ (" (4) + pwd + ") " (2) + fill3 + " (dd/mm/YYYY HH:MM:SS) ─┘" (25) ---
  local pwd_plain="${(%):-%~}"
  local l3_fixed=31
  PR_PWDLEN=""

  if (( l3_fixed + ${#pwd_plain} + 1 > TERMWIDTH )); then
    local max_pwd=$(( TERMWIDTH - l3_fixed - 1 ))
    (( max_pwd < 10 )) && max_pwd=10
    PR_PWDLEN=$max_pwd
    _PR_FILL3="$(_pr_repeat_hbar_fast 1)"
  else
    local fill3_len=$(( TERMWIDTH - l3_fixed - ${#pwd_plain} ))
    (( fill3_len < 1 )) && fill3_len=1
    _PR_FILL3="$(_pr_repeat_hbar_fast $fill3_len)"
  fi

  _PR_LINE3="${PR_CYAN}${PR_TBAR}${PR_HBAR} ${PR_GREY}(${PR_GREEN}%${PR_PWDLEN}<...<%~%<<${PR_GREY}) ${PR_CYAN}${_PR_FILL3} ${PR_BLUE}(${PR_YELLOW}%D{%d/%m/%Y %H:%M:%S}${PR_BLUE}) ${PR_CYAN}${PR_HBAR}${PR_LRCORNER}"
}

function theme_preexec {
  setopt local_options extended_glob
  _PR_CMD_START=$EPOCHREALTIME
  _PR_CMD_RUNNING=1
  if [[ "$TERM" = "screen" ]]; then
    local CMD=${1[(wr)^(*=*|sudo|-*)]}
    echo -n "\ek$CMD\e\\"
  fi
}

autoload -U add-zsh-hook
add-zsh-hook precmd  theme_precmd
add-zsh-hook preexec theme_preexec

# Need this so the prompt will work.
setopt prompt_subst

# See if we can use colors.
autoload zsh/terminfo
for color in RED GREEN YELLOW BLUE MAGENTA CYAN WHITE GREY; do
  typeset -g PR_$color="%{$terminfo[bold]$fg[${(L)color}]%}"
  typeset -g PR_LIGHT_$color="%{$fg[${(L)color}]%}"
done
PR_NO_COLOUR="%{$reset_color%}"

# Modify Git prompt (no leading space so parentheses wrap cleanly)
ZSH_THEME_GIT_PROMPT_PREFIX="on %{$fg[green]%}"
ZSH_THEME_GIT_PROMPT_SUFFIX="%{$reset_color%}"
ZSH_THEME_GIT_PROMPT_DIRTY=""
ZSH_THEME_GIT_PROMPT_CLEAN=""

ZSH_THEME_GIT_PROMPT_ADDED="%{$fg[green]%} %{%G✚%}"
ZSH_THEME_GIT_PROMPT_MODIFIED="%{$fg[blue]%} %{%G✹%}"
ZSH_THEME_GIT_PROMPT_DELETED="%{$fg[red]%} %{%G✖%}"
ZSH_THEME_GIT_PROMPT_RENAMED="%{$fg[magenta]%} %{%G➜%}"
ZSH_THEME_GIT_PROMPT_UNMERGED="%{$fg[yellow]%} %{%G═%}"
ZSH_THEME_GIT_PROMPT_UNTRACKED="%{$fg[cyan]%} %{%G✭%}"
ZSH_THEME_GIT_PROMPT_AHEAD="%{$fg[cyan]%} %{%G↑%}"
ZSH_THEME_GIT_PROMPT_BEHIND="%{$fg[magenta]%} %{%G↓%}"
ZSH_THEME_GIT_PROMPT_DIVERGED="%{$fg[yellow]%} %{%G↕%}"
ZSH_THEME_GIT_PROMPT_STASHED="%{$fg[yellow]%} %{%G⚑%}"

# Use extended characters to look nicer if supported.
if [[ "${langinfo[CODESET]}" = UTF-8 ]]; then
  PR_SET_CHARSET=""
  PR_HBAR="─"
  PR_ULCORNER="┌"
  PR_TBAR="├"
  PR_RTBAR="┤"
  PR_LLCORNER="└"
  PR_LRCORNER="┘"
  PR_URCORNER="┐"
else
  typeset -g -A altchar
  set -A altchar ${(s..)terminfo[acsc]}
  PR_SET_CHARSET="%{$terminfo[enacs]%}"
  PR_SHIFT_IN="%{$terminfo[smacs]%}"
  PR_SHIFT_OUT="%{$terminfo[rmacs]%}"
  PR_HBAR="${PR_SHIFT_IN}${altchar[q]:--}${PR_SHIFT_OUT}"
  PR_ULCORNER="${PR_SHIFT_IN}${altchar[l]:--}${PR_SHIFT_OUT}"
  PR_TBAR="${PR_SHIFT_IN}${altchar[t]:-+}${PR_SHIFT_OUT}"
  PR_RTBAR="${PR_SHIFT_IN}${altchar[u]:-+}${PR_SHIFT_OUT}"
  PR_LLCORNER="${PR_SHIFT_IN}${altchar[m]:--}${PR_SHIFT_OUT}"
  PR_LRCORNER="${PR_SHIFT_IN}${altchar[j]:--}${PR_SHIFT_OUT}"
  PR_URCORNER="${PR_SHIFT_IN}${altchar[k]:--}${PR_SHIFT_OUT}"
fi

# Decide if we need to set titlebar text.
case $TERM in
  xterm*)
    PR_TITLEBAR=$'%{\e]0;%(!.-=*[ROOT]*=- | .)%n@%m:%~ | ${COLUMNS}x${LINES} | %y\a%}'
    ;;
  screen)
    PR_TITLEBAR=$'%{\e_screen \005 (\005t) | %(!.-=[ROOT]=- | .)%n@%m:%~ | ${COLUMNS}x${LINES} | %y\e\\%}'
    ;;
  *)
    PR_TITLEBAR=""
    ;;
esac

# Decide whether to set a screen title
if [[ "$TERM" = "screen" ]]; then
  PR_STITLE=$'%{\ekzsh\e\\%}'
else
  PR_STITLE=""
fi

# Line 1 (highlighted bar): ┌─ user@host:tty ───...─── (CPU/MEM/Rem) ─┐
# Line 2:                   ├─ (git) ───...─── (dev info) ─┤
# Line 3:                   ├─ (dir) ───...─── (dd/mm/YYYY HH:MM:SS) ─┘
# Line 4:                   └─ (#history · ⏱ exec_time)──>
# Exact #2D3C37 background with light theme-matched cyan/blue/green/grey foregrounds
PR_L1_BG="%{"$'\e[48;2;45;60;55m'"%}"
PR_L1_CYAN="%{"$'\e[1;96m'"%}"
PR_L1_BLUE="%{"$'\e[1;38;5;75m'"%}"
PR_L1_GREEN="%{"$'\e[1;92m'"%}"
PR_L1_GREY="%{"$'\e[38;5;250m'"%}"
PR_L1_RED="%{"$'\e[1;91m'"%}"

PROMPT='${PR_SET_CHARSET}${PR_STITLE}${(e)PR_TITLEBAR}${PR_L1_BG}${PR_L1_CYAN}${PR_ULCORNER}${PR_HBAR} %(!.${PR_L1_RED}ROOT.${PR_L1_CYAN}%n)${PR_L1_GREY}@${PR_L1_GREEN}%m:%l ${PR_L1_CYAN}${_PR_FILL1} ${PR_L1_BLUE}(${_PR_SYS_COLOR}${PR_L1_BLUE}) ${PR_L1_CYAN}${PR_HBAR}${PR_URCORNER}${PR_NO_COLOUR}
$(_pr_render_middle)
${PR_CYAN}${PR_LLCORNER}${PR_HBAR} ${PR_BLUE}(${PR_MAGENTA}#%!${PR_GREY} · ${_PR_EXEC_COLOR}⏱ ${_PR_EXEC_TIME}%(1j. ${PR_GREY}· ${PR_YELLOW}⚙ %j.)${PR_BLUE})${PR_CYAN}${PR_HBAR}${PR_HBAR}>${PR_NO_COLOUR} '

# Show exit code on the right only when non-zero
RPROMPT='%(?..%{$fg_bold[red]%}%? ↵%{$reset_color%})'

PS2='${PR_CYAN}${PR_HBAR}${PR_BLUE}${PR_HBAR}(${PR_LIGHT_GREEN}%_${PR_BLUE})${PR_HBAR}${PR_CYAN}${PR_HBAR}${PR_NO_COLOUR} '
