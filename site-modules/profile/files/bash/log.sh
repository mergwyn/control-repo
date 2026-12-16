#!/usr/bin/env bash
# log.sh - logging helpers; source me.
[[ -n ${_LOG_SH_LOADED:-} ]] && return 0
_LOG_SH_LOADED=1

declare -gA _LOG_NUM=([SILENT]=0 [CRITICAL]=1 [ERROR]=2 [WARN]=3 [NOTICE]=4 [INFO]=5 [DEBUG]=6)
declare -gA _LOG_SYSLOG=([CRITICAL]=crit [ERROR]=err [WARN]=warning [NOTICE]=notice [INFO]=info [DEBUG]=debug)
declare -gA _LOG_SD=([CRITICAL]='<2>' [ERROR]='<3>' [WARN]='<4>' [NOTICE]='<5>' [INFO]='<6>' [DEBUG]='<7>')

declare -gi OUTPUTCOUNT=0
_LOG_TAG=${LOG_TAG:-${0##*/}}

# Resolve once, at load time
_log_init() {
  local dest=${LOGDEST:-auto}
  if [[ $dest == auto ]]; then
    if   [[ -n ${JOURNAL_STREAM:-} ]]; then dest=journal   # systemd unit
    elif [[ -t 2 ]];                   then dest=tty
    else                                    dest=syslog    # cron, ssh -T, etc.
    fi
  fi
  _LOG_MODE=$dest

  _LOG_MAX=${_LOG_NUM[${LOGLEVEL:-NOTICE}]:-}
  if [[ -z $_LOG_MAX ]]; then
    _LOG_MAX=4
    printf '%s: invalid LOGLEVEL %q, using NOTICE\n' "$_LOG_TAG" "$LOGLEVEL" >&2
  fi
}
_log_init

_log() {
  { local -; set +x; } 2>/dev/null        # silence xtrace inside logger; restored on return
  local level=$1; shift
  (( ${_LOG_NUM[$level]} <= _LOG_MAX )) || return 0
  OUTPUTCOUNT+=1
  local msg="$*" line
  case $_LOG_MODE in
    journal)
      while IFS= read -r line; do printf '%s%s\n' "${_LOG_SD[$level]}" "$line" >&2; done <<<"$msg" ;;
    tty)
      printf '%s\n' "$msg" >&2 ;;
    syslog)
      logger -t "${_LOG_TAG}[$$]" -p "user.${_LOG_SYSLOG[$level]}" -- "$msg" ;;
    stderr)   # plain, no prefixes (containers, tests)
      printf '%s\n' "$msg" >&2 ;;
  esac
}

log_critical() { _log CRITICAL "$@"; }
log_error()    { _log ERROR    "$@"; }
log_warn()     { _log WARN     "$@"; }
log_notice()   { _log NOTICE   "$@"; }
log_info()     { _log INFO     "$@"; }
log_debug()    { _log DEBUG    "$@"; }
log_die()      { log_critical "$@"; exit 1; }

# Pipe a command's output through the logger: cmd 2>&1 | log_output [LEVEL]
log_output() {
  local level=${1:-ERROR} line
  while IFS= read -r line; do _log "$level" "$line"; done
}
