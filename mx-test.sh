#!/bin/sh -
#@ See usage() below.
#@ Note: MUST be edited as LATIN1!
#@ P.S.: some redundancy cannot be avoided (it seems).
#@ TODO get rid of ${old} style syntax
#
# Public Domain

: ${UTF8_LOCALE:=} # else auto-detect
: ${HONOURS_READONLY_NOT:=} # file-system/user "can"; else auto-detect
: ${FS_TIME_RES:=1} # file-system time resolution
: ${OSSL_NEWKEY_SPEC:=rsa:2048} # to avoid future "key too small"
: ${OSSL_SMIME_SIGN_DIGEST:=sha256} # sha1|sha256|sha3-256|sha3-512
: ${ADDARGS:=}

## -- >8 -- 8< -- ##

: ${OBJDIR:=.obj}
: ${JOBNO:=}
: ${JOBWAIT:=42}
: ${JOBMON:=y}
: ${SKIPTEST:=}

: ${KEEP_DATA:=}
: ${NO_COLOUR:=}

: ${ALL_TESTS_DUMPERR:=}
: ${TEST_NO_CLEANUP:=}

# XXX LONG Note valgrind has problems with FDs in forked childs, which causes
# XXX UNTESTED some tests to fail (FD is rewound and thus will be dumped twice)
MEMTESTER= #'valgrind --leak-check=full --log-file=.vl-%p '

export \
	UTF8_LOCALE HONOURS_READONLY_NOT FS_TIME_RES \
		OSSL_NEWKEY_SPEC OSSL_SMIME_SIGN_DIGEST ADDARGS \
	\
	OBJDIR JOBNO JOBWAIT JOBMON SKIPTEST \
	KEEP_DATA NO_COLOUR \
	ALL_TESTS_DUMPERR TEST_NO_CLEANUP \
	\
	MEMTESTER

## -- >8 -- 8< -- ##

# Note: until we reexec to get the configured $SHELL we may not use any newer or more sophisticated constructs
# like for example $( subshell )!

# ..but allow early shell replacement for really weird situations
# Re-exec ourselves with the "correct" $SHELL, if not already
if [ -n "$TEST_SHELL" ]; then
	MAILX__CC_TEST_RUNNING=...
	export MAILX__CC_TEST_RUNNING
	i=$TEST_SHELL
	unset TEST_SHELL
	exec $i "$0" "$@"
elif [ "$MAILX__CC_TEST_RUNNING" = ... ]; then
	unset MAILX__CC_TEST_RUNNING
	TEST_SHELL=y
fi

# environ,usage,argv {{{
LC_ALL=C LANG=C TZ=UTC
export LC_ALL LANG TZ

usage() {
	cat >&2 <<'_EOT'
Synopsis: [OBJDIR=x] mx-test.sh [OPTS] check mailx-binary [:SKIPTEST:]
Synopsis: [OBJDIR=x] mx-test.sh [OPTS] run-test mailx-binary [:TEST:]
Synopsis: [OBJDIR=x] mx-test.sh [OPTS]

 check EXE [:SKIPTEST:]
   run test series, exit status.  [:SKIPTEST:]s are excluded
 run-test EXE [:TEST:]
   run all or only the given TESTs, keep failed test result files.
   If run "in a git(1) checkout" with the [test-out] branch available,
   it will create file diff(1)erences upon checksum errors

Options:

 --keep-data
   or $KEEP_DATA: keep generated output files, error or not
 --no-colour
   or $NO_COLOUR: no colour (for example to: grep ^ERROR).
   $ALL_TESTS_DUMPERR in addition for even easier grep ^ERROR handling

EXE is either an absolute path or interpreted relative to $OBJDIR.
$JOBNO could denote number of parallel jobs, $JOBWAIT a timeout, and
$JOBMON controls usage of "set -m".  $FS_TIME_RES filesystem resolution.
$UTF8_LOCALE a usable UTF-8 capable locale.
_EOT
	exit 1
}

if [ -z "$MAILX__CC_TEST_RUNNING" ]; then
	CHECK= RUN_TEST= MAILX=

	while [ $# -gt 0 ]; do
		if [ "$1" = --keep-data ]; then
			KEEP_DATA=y
			shift
		elif [ "$1" = --no-colour ]; then
			NO_COLOUR=y
			shift
		elif [ "$1" = -h ] || [ "$1" = --help ]; then
			usage
			exit 0
		else
			break
		fi
	done

	if [ "$1" = check ]; then
		CHECK=1 MAILX=$2
		shift 2
		SKIPTEST="$@ $SKIPTEST"
		echo 'Mode: check, binary: '"$MAILX"
	elif [ "$1" = run-test ]; then
		[ $# -ge 2 ] || usage
		RUN_TEST=1 MAILX=$2
		shift 2
		echo 'Mode: run-test, binary: '"$MAILX"
	else
		[ $# -eq 0 ] || usage
		echo 'Mode: full compile test, this will take a long time...'
		MAILX__CC_TEST_NO_DATA_FILES=1
		export MAILX__CC_TEST_NO_DATA_FILES
	fi

	export CHECK RUN_TEST MAILX  KEEP_DATA NO_COLOUR
fi
#}}}

# Config {{{
# Instead of figuring out the environment in here, require a configured build system and include that!  Our makefile
# and configure ensure that this test does not run in the configured, but the user environment nonetheless!

i=
while :; do
	if [ -f ./mk-config.env ]; then
		break
	elif [ -f snailmail.jpg ] && [ -f "$OBJDIR"/mk-config.env ]; then
		i=`pwd`/ # not from environment, sic
		cd "$OBJDIR"
		break
	else
		echo >&2 'S-nail/S-mailx is not configured.'
		echo >&2 'This test script requires the shell environment that only the'
		echo >&2 'configuration script can figure out, even if used to test'
		echo >&2 'a different binary than the one that would be produced!'
		echo >&2 '(The information will be in ${OBJDIR:=.obj}/mk-config.env.)'
		echo >&2 'Hit RETURN to run "make config"'
		read l
		make config
	fi
done

. ./mk-config.env

# Re-exxec ourselves with the "correct" $SHELL, if not already or $TEST_SHELL
if [ -z "$TEST_SHELL$MAILX__CC_TEST_RUNNING" ]; then
	MAILX__CC_TEST_RUNNING=y
	export MAILX__CC_TEST_RUNNING
	exec $SHELL "$i$0" "$@"
fi

# We need *stealthmua* regardless of $SOURCE_DATE_EPOCH, the program name as such is a compile-time variable
. ${TOPDIR}gen-test-ada.sh
ARGS='-:/ -Sdotlock-disable -Smta=test -Smta-bcc-ok -Smemdebug -Sstealthmua'
	ARGS=$ARGS' -Smime-encoding=quoted-printable -Scharset-8bit=UTF-8 -Snosave'
	ARGS=$ARGS' -Smailcap-disable -Smimetypes-load-control='
ARGS="$ARGS $OKEY_BLTIN_ADAS $ADDARGS"
NOBATCH_ARGS=$ARGS' -Sexpandaddr'
	ARGS=$ARGS' -Sexpandaddr=restrict -#'
ADDARG_UNI=-Sttycharset=UTF-8
CONF=../make.rc
# XXX BODY,MBOX,ERR: leading dot reminiscent
BODY=./.cc-body.txt
MBOX=./.cc-test.mbox
E=./.cc-test.err # Covers some which cannot be checksummed; not quoted!
E0=./.cc-test0.err # Empty file expected
EX=./.cc-testx.err # Non-empty file expected
MAIL=/dev/null
TMPDIR=$($pwd)

export ARGS NOBATCH_ARGS ADDARG_UNI CONF BODY MBOX ERR MAIL TMPDIR

# When testing mass mail/loops, maximum number of recipients/loops.
# TODO note we do not gracefully handle ARG_MAX excess yet!
# Those which use this have checksums for 2001 and 201.  Some use the smaller automatically if +debug.
# With KEEP_DATA all cases run!
LOOPS_BIG=2001 LOOPS_SMALL=201
: ${LOOPS_MAX:=$LOOPS_SMALL} ${LOOPS_MAX_OTHER:=$LOOPS_BIG}
#}}}

# Setup and exec support {{{

# Wed Oct  2 01:50:07 UTC 1996
SOURCE_DATE_EPOCH=844221007
export SOURCE_DATE_EPOCH

unset POSIXLY_CORRECT LOGNAME USER

# Since we invoke $MAILX from within several directories we need a fully qualified path.  Or at least something similar
{ echo $MAILX | $grep -q ^/; } || MAILX="$TMPDIR"/$MAILX
RAWMAILX=$MAILX

# "sh -c -- 'echo yes'" must echo "yes"; FreeBSD #264319, #220587: work around
if [ $("$VAL_SHELL" -c -- 'echo yes' 2>/dev/null) = yes ]; then
	T_MAILX= T_SH=
else
	echo '! '"$VAL_SHELL"' cannot deal with "-c -- ARG", using workaround'
	T_MAILX=./t.mailx.sh T_SH=./t.sh.sh
	$rm -f $T_MAILX $T_SH
	$cat > $T_MAILX <<_EOT
#!$VAL_SHELL
SHELL=$TMPDIR/$T_SH
export SHELL
exec $MAILX "\$@"
_EOT
	$cat > $T_SH <<_EOT
#!$VAL_SHELL
shift 2
exec $VAL_SHELL -c "\$@"
_EOT
	$chmod 0755 $T_MAILX $T_SH
	MAILX=$TMPDIR/$T_MAILX
fi

[ -x "$MAILX" ] || usage
MAILX="$MEMTESTER$MAILX"
export RAWMAILX MAILX

# We want an UTF-8 locale, and HONOURS_READONLY_NOT {{{
if [ -n "${CHECK}${RUN_TEST}" ]; then
	if [ -z "${UTF8_LOCALE}" ]; then
		# Try ourselves via nl_langinfo(CODESET) first (requires a new version)
		if command -v "${RAWMAILX}" >/dev/null 2>&1 && (</dev/null ${RAWMAILX} -:/ -#) >/dev/null 2>&1; then
			echo 'Trying to detect UTF-8 locale via '"${RAWMAILX}"
			# C,POSIX last due to faulty localedef(1) result of GNU C lib 2.3[24]
			i=$(</dev/null LC_ALL=de_DE.utf8 ${RAWMAILX} ${ARGS} -X '
				\define cset_test {
					\if "${charset-locale}" =%?case utf
						\ec "$LC_ALL"
						\xit 0
					\end
					\if ${#} -gt 0
						\se LC_ALL=${1}
						\shift
						\xcall cset_test "${@}"
					\end
					\xit 1
				}
				\call cset_test \
					de_DE.UTF-8 \
					zh_CN.utf8 zh_CN.UTF-8 \
					ru_RU.utf8 ru_RU.UTF-8 \
					en_GB.utf8 en_GB.UTF-8 en_US.utf8 en_US.UTF-8 \
					POSIX.utf8 POSIX.UTF-8 \
					C.utf8 C.UTF-8
			' 2>/dev/null)
			[ $? -eq 0 ] && UTF8_LOCALE=$i
		fi

		if [ -z "${UTF8_LOCALE}" ] && (locale yesexpr) >/dev/null 2>&1; then
			echo 'Trying to detect UTF-8 locale via locale -a'
			UTF8_LOCALE=$(locale -a | { m=
				while read n; do
					if { echo ${n} | ${grep} -i -e utf8 -e utf-8; } >/dev/null 2>&1; then
						m=${n}
						if { echo ${n} | ${grep} -e POSIX -e en_EN -e en_US; } \
									>/dev/null 2>&1; then
							break
						fi
					fi
				done
				echo ${m}
			})
		fi
	fi

	if [ -n "${UTF8_LOCALE}" ]; then
		echo 'Using Unicode locale '${UTF8_LOCALE}
	else
		echo 'No Unicode locale found, disabling Unicode tests'
	fi

	if [ -z "${HONOURS_READONLY_NOT}" ]; then
		trap "${rm} -f ./.tisrdonly" EXIT
		trap "exit 1" HUP INT TERM
		printf '' > ./.tisrdonly
		${chmod} 0444 ./.tisrdonly
		if (printf 'no\n' > ./.tisrdonly) >/dev/null 2>&1 && test -s ./.tisrdonly; then
			HONOURS_READONLY_NOT=y
		else
			HONOURS_READONLY_NOT=
		fi
		${rm} -f ./.tisrdonly
		trap '' EXIT HUP INT TERM
	fi
fi

export UTF8_LOCALE HONOURS_READONLY_NOT
#}}}

GIT_REPO=
[ -d ../.git ] && [ -z "$MAILX__CC_TEST_NO_DATA_FILES" ] && GIT_REPO=1
FILTER_ERR=:
DEVELDIFF= DUMPERR=
TESTS_PERFORMED=0 TESTS_OK=0 TESTS_FAILED=0 TESTS_SKIPPED=0
JOBS=0 JOBLIST= JOBREAPER= JOBSYNC=
	JOB_MSG_ID= # per JOB!
SUBSECOND_SLEEP=
	( sleep .1 ) >/dev/null 2>&1 && SUBSECOND_SLEEP=y

	TESTS_NET_TEST=
	[ "$OPT_NET_TEST" = 1 ] && [ -x ./net-test ] && TESTS_NET_TEST=1
	export TESTS_NET_TEST

COLOR_ERR_ON= COLOR_ERR_OFF=  COLOR_DBGERR_ON= COLOR_DBGERR_OFF=
COLOR_WARN_ON= COLOR_WARN_OFF=
COLOR_OK_ON= COLOR_OK_OFF=
ESTAT=0
TEST_NAME=

$rm -rf ./t.*.d ./t.*.io ./t.*.result ./t.time.out ./t.tls.db
trap "
	jobreaper_stop
	[ -z \"$TEST_NO_CLEANUP\" ] &&
		$rm -rf ./t.*.d ./t.*.io ./t.*.result ./t.time.out ./t.tls.db $T_MAILX $T_SH
" EXIT
trap "exit 1" HUP INT QUIT TERM

# JOBS {{{
jobs_max() { :; }

if [ -n "${JOBNO}" ]; then
	if { echo ${JOBNO} | grep -q -e '^[0-9]\{1,\}$'; }; then :; else
		echo >&2 '$JOBNO='${JOBNO}' is not a valid number, using 1'
		JOBNO=1
	fi
else
	jobs_max() {
		# The user desired variant
		if ( echo "${MAKEFLAGS}" | ${grep} -- -j ) >/dev/null 2>&1; then
			i=$(echo "${MAKEFLAGS}" | ${sed} -e 's/^.*-j[	 ]*\([0-9]\{1,\}\).*$/\1/')
			if ( echo "${i}" | grep -q -e '^[0-9]\{1,\}$' ); then
				printf 'Job number derived from MAKEFLAGS: %s\n' ${i}
				JOBNO=${i}
				[ "${JOBNO}" -eq 0 ] && JOBNO=1
				return
			fi
		fi

		# The actual hardware
		printf 'all:\n' > t.mk.io
		if ( ${MAKE} -j 10 -f t.mk.io ) >/dev/null 2>&1; then
			JOBNO=
			if [ -z "${JOBNO}" ] && command -v nproc >/dev/null 2>&1; then
				i=$(nproc 2>/dev/null)
				[ ${?} -eq 0 ] && JOBNO=${i}
			fi
			# FreeBSD?
			if [ -z "${JOBNO}" ] && command -v cpuset >/dev/null 2>&1 && (cpuset --count) >/dev/null 2>&1; then
				i=$(cpuset --count 2>/dev/null)
				[ ${?} -eq 0 ] && JOBNO=${i}
			fi
			# Many (but may reflect global, not the processes' reality)
			if [ -z "${JOBNO}" ] && command -v getconf >/dev/null 2>&1; then
				i=$(getconf _NPROCESSORS_ONLN 2>/dev/null)
				[ ${?} -eq 0 ] && JOBNO=${i}
				if [ -z "${JOBNO}" ]; then
					# OpenBSD
					i=$(getconf NPROCESSORS_ONLN 2>/dev/null)
					[ ${?} -eq 0 ] && JOBNO=${i}
				fi
			fi
			# SunOS 5.9 ++
			if [ -z "${JOBNO}" ] && command -v kstat >/dev/null 2>&1; then
				i=$(PERL5OPT= kstat -p cpu | ${awk} '
						BEGIN{no=0; FS=":"}
						{if($2 > no) max = $2; next}
						END{print ++max}
					' 2>/dev/null)
				[ ${?} -eq 0 ] && JOBNO=${i}
			fi
			if [ -n "${JOBNO}" ]; then
				printf 'Job number derived from CPU number: %s\n' ${JOBNO}
			else
				printf 'Unable to detect CPU number, using one job\n'
				JOBNO=1
			fi
		fi
	}
fi

jobreaper_start() {
	case "${JOBMON}" in
	[yY]*)
		# There were problems when using monitor mode with mksh
		i=$(env -i ${SHELL} -c 'echo $KSH_VERSION')
		if [ -n "${i}" ]; then
			if [ "${i}" != "${i#*MIRBSD}" ]; then
				JOBMON=
			fi
		fi

		if [ -n "${JOBMON}" ]; then
			( set -m ) </dev/null >/dev/null 2>&1 || JOBMON=
		fi

		if [ -z "${JOBMON}" ]; then
			printf >&2 '%s! $JOBMON: $SHELL %s incapable, disabled!%s\n' \
				"${COLOR_ERR_ON}" "${SHELL}" "${COLOR_ERR_OFF}"
			printf >&2 '%s!  No process groups available, killed tests may leave process "zombies"!%s\n' \
				"${COLOR_ERR_ON}" "${COLOR_ERR_OFF}"
		fi
		;;
	*)
		JOBMON=
		;;
	esac
}

jobreaper_stop() {
	if [ ${JOBS} -gt 0 ]; then
		echo 'Cleaning up running jobs'
		[ -n "${JOBREAPER}" ] && kill -KILL ${JOBREAPER} >/dev/null 2>&1
		jtimeout
		wait ${JOBLIST}
		JOBLIST=
	fi
}

jspawn() {
	if [ ${JOBNO} -gt 1 ]; then
		# We are spawning multiple jobs..
		[ ${JOBS} -eq 0 ] && printf '...'
		printf ' [%s=%s]' ${JOBS} "${1}"
	else
		# Assume problems exist, do not let user keep hanging on terminal
		if [ -n "${RUN_TEST}" ]; then
			printf '... [%s]\n' "${1}"
		fi
	fi

	if [ -n "${CHECK}" ] && [ -n "${SKIPTEST}" ]; then
		i="${@}"
		j="${1}"
		k=
		set -- ${SKIPTEST}
		SKIPTEST=
		while [ ${#} -gt 0 ]; do
			if [ "${1}" != "${j}" ]; then
				SKIPTEST="${SKIPTEST} ${1}"
			elif [ -z "${k}" ]; then
				k=y
				t_echoskip_job ${1}
			fi
			shift
		done
		[ -n "${k}" ] && return
		set -- "${i}"
	fi

	if [ ${JOBNO} -gt 1 ]; then
		JOBS=$(add ${JOBS} 1)
	else
		JOBS=1
	fi

	[ -n "${JOBMON}" ] && set -m >/dev/null 2>&1
	( # Place the job in its own directory to ease file management
		trap '' EXIT HUP INT QUIT TERM USR1 USR2
		JOB_MSG_ID=
		${mkdir} t.${JOBS}.d && cd t.${JOBS}.d &&
			eval t_${1} ${JOBS} ${1} &&
			${rm} -f ../t.${JOBS}.id
	) > t.${JOBS}.io </dev/null & # 2>&1 </dev/null &
	i=${!}
	[ -n "${JOBMON}" ] && set +m >/dev/null 2>&1
	JOBLIST="${JOBLIST} ${i}"
	printf '%s\n%s\n' ${i} ${1} > t.${JOBS}.id

	# ..until we should sync or reach the maximum concurrent number
	[ ${JOBS} -lt ${JOBNO} ] && return

	jsync 1
}

jsync() { # with arg: _do_ sync
	if [ ${JOBS} -eq 0 ]; then
		[ -n "${TEST_ANY}" ] && printf '\n'
		TEST_ANY=
		return
	fi
	[ -z "${JOBSYNC}" ] && [ ${#} -eq 0 ] && return

	[ ${JOBNO} -ne 1 ] && printf ' .. waiting\n'

	# Start an asynchronous notify process
	${rm} -f ./t.time.out
	(
		sleep ${JOBWAIT} &
		sleeper=${!}
		trap "kill -TERM ${sleeper}; exit 1" HUP INT TERM
		wait ${sleeper}
		trap '' HUP INT TERM
		printf '' > ./t.time.out
	) </dev/null >/dev/null 2>&1 &
	JOBREAPER=${!}

	# Then loop a while, looking out for collecting tests
	loops=0
	while :; do
		[ -f ./t.time.out ] && break
		alldone=1
		i=0
		while [ ${i} -lt ${JOBS} ]; do
			i=$(add ${i} 1)
			[ -f t.${i}.id ] || continue
			alldone=
			break
		done
		[ -n "${alldone}" ] && break

		if [ -z "${SUBSECOND_SLEEP}" ]; then
			loops=$(add ${loops} 1)
			[ ${loops} -lt 111 ] && continue
			sleep 1 &
		else
			sleep .25 &
		fi
		wait ${!}
	done

	if [ -f ./t.time.out ]; then
		${rm} -f ./t.time.out
		jtimeout
	else
		kill -TERM ${JOBREAPER} >/dev/null 2>&1
	fi
	wait ${JOBREAPER}
	JOBREAPER=

	# Now collect the zombies
	wait ${JOBLIST}
	JOBLIST=

	# Update global counters
	i=0
	while [ ${i} -lt ${JOBS} ]; do
		i=$(add ${i} 1)

		[ -s t.${i}.io ] && ${cat} t.${i}.io
		if [ -n "${DUMPERR}" ] && [ -s ./t.${i}.d/${E} ]; then
			printf '%s [Debug/Devel: nullified errors]\n' "${COLOR_DBGERR_ON}"
			while read l; do
				printf '   %s\n' "${l}"
			done < t.${i}.d/${E}
			printf '%s' "${COLOR_DBGERR_OFF}"
		fi

		if [ -f t.${i}.id ]; then
			{ read pid; read desc; } < t.${i}.id
			desc=${desc#${desc%%[! ]*}}
			desc=${desc%${desc##*[! ]}}
			[ -s t.${i}.io ] && printf >&2 '\n'
			printf >&2 '%s!! Timeout: reaped job %s [%s]%s\n' \
				"${COLOR_ERR_ON}" ${i} "${desc}" "${COLOR_ERR_OFF}"
			TESTS_FAILED=$(add ${TESTS_FAILED} 1)
		elif [ -s t.${i}.result ]; then
			read es tp to tf ts < t.${i}.result
			TESTS_PERFORMED=$(add ${TESTS_PERFORMED} ${tp})
			TESTS_OK=$(add ${TESTS_OK} ${to})
			TESTS_FAILED=$(add ${TESTS_FAILED} ${tf})
			TESTS_SKIPPED=$(add ${TESTS_SKIPPED} ${ts})
			[ "${es}" != 0 ] && ESTAT=${es}
		else
			TESTS_FAILED=$(add ${TESTS_FAILED} 1)
			ESTAT=1
		fi
	done

	[ -z "${TEST_NO_CLEANUP}" ] && ${rm} -rf ./t.*.d ./t.*.id ./t.*.io t.*.result ./t.time.out

	JOBS=0 TEST_ANY=
}

jtimeout() {
	i=0
	while [ ${i} -lt ${JOBS} ]; do
		i=$(add ${i} 1)
		if [ -f t.${i}.id ] && read pid < t.${i}.id >/dev/null 2>&1 && kill -0 ${pid} >/dev/null 2>&1; then
			j=${pid}
			[ -n "${JOBMON}" ] && j=-${j}
			kill -KILL ${j} >/dev/null 2>&1
		else
			${rm} -f t.${i}.id
		fi
	done
}
#}}}

# add, modulo, color_init, have_feat, echoes, checks, $FILTER_ERR impls {{{
if ( [ "$((1 + 1))" = 2 ] ) >/dev/null 2>&1; then
	add() { echo "$(($1 + $2))"; }
	sub() { echo "$(($1 - $2))"; }
	modulo() { echo "$(($1 % $2))"; }
else
	add() { $awk 'BEGIN{print '$1' + '$2'}'; }
	sub() { $awk 'BEGIN{print '$1' - '$2'}'; }
	modulo() { $awk 'BEGIN{print '$1' % '$2'}'; }
fi

color_init() {
	[ -n "$NO_COLOUR" ] && return
	# We do not want color for "make test > .LOG"!
	if [ -t 1 ] && command -v tput >/dev/null 2>&1; then
		{ sgr0=$(tput sgr0); } 2>/dev/null
		[ $? -eq 0 ] || return
		{ saf1=$(tput setaf 1); } 2>/dev/null
		[ $? -eq 0 ] || return
		{ saf2=$(tput setaf 2); } 2>/dev/null
		[ $? -eq 0 ] || return
		{ saf3=$(tput setaf 3); } 2>/dev/null
		[ $? -eq 0 ] || return
		{ saf5=$(tput setaf 5); } 2>/dev/null
		[ $? -eq 0 ] || return
		{ b=$(tput bold); } 2>/dev/null
		[ $? -eq 0 ] || return

		COLOR_ERR_ON=$saf1$b COLOR_ERR_OFF=$sgr0
		COLOR_DBGERR_ON=$saf5 COLOR_DBGERR_OFF=$sgr0
		COLOR_WARN_ON=$saf3$b COLOR_WARN_OFF=$sgr0
		COLOR_OK_ON=$saf2 COLOR_OK_OFF=$sgr0
		unset saf1 saf2 saf3 b
	fi
}

have_feat() {
	</dev/null $RAWMAILX $ARGS -X '
		\if $features !% ,+'"$1"',
			\xit 1
		\end
	' 2>/dev/null
}

t_prolog() {
	shift
	ESTAT=0 TESTS_PERFORMED=0 TESTS_OK=0 TESTS_FAILED=0 TESTS_SKIPPED=0 TEST_NAME=$1 TEST_ANY=
	printf '%s[%s]%s\n' "" "$TEST_NAME" ""
}

t_epilog() {
	[ -n "$TEST_ANY" ] && printf '\n'
	printf '%s %s %s %s %s\n' \
		$ESTAT $TESTS_PERFORMED $TESTS_OK $TESTS_FAILED $TESTS_SKIPPED > ../t.$1.result
}

t_echo() {
	[ -n "$TEST_ANY" ] && __i__=' ' || __i__=
	printf "$__i__"'%s' "$*"
	TEST_ANY=1
}

t_echook() {
	[ -n "$TEST_ANY" ] && __i__=' ' || __i__=
	printf "$__i__"'%s%s:ok%s' "$COLOR_OK_ON" "$*" "$COLOR_OK_OFF"
	TEST_ANY=1
}

t_echoerr() {
	ESTAT=1
	t_echo0err "$@"
}

t_echo0err() {
	[ -n "$TEST_ANY" ] && __i__="\n" || __i__=
	printf "$__i__"'%sERROR: %s%s\n' "$COLOR_ERR_ON" "$*" "$COLOR_ERR_OFF"
	TEST_ANY=
}

t_echowarn() {
	[ -n "$TEST_ANY" ] && __i__=' ' || __i__=
	printf "$__i__"'%s%s%s' "$COLOR_WARN_ON" "$*" "$COLOR_WARN_OFF"
	TEST_ANY=1
}

t_echoskip() {
	[ -n "$TEST_ANY" ] && __i__=' ' || __i__=
	printf "$__i__"'%s%s[skip]%s' "$COLOR_WARN_ON" "$*" "$COLOR_WARN_OFF"
	TEST_ANY=1
	TESTS_SKIPPED=$(add $TESTS_SKIPPED 1)
}

t_echoskip_job() {
	printf '%s[skip]%s' "$COLOR_WARN_ON" "$COLOR_WARN_OFF"
	TESTS_SKIPPED=$(add $TESTS_SKIPPED 1)
}

ckasync() {
	e=${?} tid=${1} eestat=${2} f=${3}
	if [ ${#} -lt 3 ] || [ "$eestat" != - ]; then
		echo >&2 'IMPLERR ck_async: '${*}
		exit 127
	fi
	while :; do
		[ -f "${f}" ] && break
		t_echowarn "[${tid}:async=wait]"
		sleep 1 &
		wait ${!}
	done
	ck_it '' '' "${e}" "${@}"
}

ck() { # tid eestat file cksum [cksum error <> $EX]
	ck_it '' '' "${?}" "${@}"
}

ck0() { # tid eestat file [cksum error <> $EX]
	e=${?}
	if [ ${#} -lt 3 ] || [ ${#} -gt 4 ]; then
		echo >&2 'IMPLERR ck0: '${*}
		return 1
	fi
	ck_it y '' "${e}" "${@}" "${4}"
}

ck0e0() { # tid eestat file
	e=${?}
	if [ ${#} -ne 3 ]; then
		echo >&2 'IMPLERR ck0e0: '${*}
		return 1
	fi
	ck_it y y "${e}" "${@}"
}

cke0() { # tid eestat file cksum
	e=${?}
	if [ ${#} -ne 4 ]; then
		echo >&2 'IMPLERR cke0: '${*}
		return 1
	fi

	ck_it '' y "${e}" "${@}"
}

ck_it() { # check-empty-$f check-empty-$E0 real-$? . . file cksum [cksum-$EX] {{{
	ck0=${1} cke0=${2} restat=${3} tid=${4} eestat=${5} f=${6} s=${7} es=${8}
	if [ -n "${es}" ] && [ -n "${cke0}" ]; then
		echo >&2 'IMPLERR ck_it: '${*}
		return 1
	fi

	TESTS_PERFORMED=$(add ${TESTS_PERFORMED} 1)

	check__bad= check__runx=

	if [ "${eestat}" != - ] && [ "${restat}" != "${eestat}" ]; then
		ESTAT=1
		t_echoerr "${tid}: bad-status: ${restat} != ${eestat}"
		check__bad=1
	fi

	if [ -f "${f}" ]; then
		csum="$(${cksum} < "${f}" | ${sed} -e 's/[	 ]\{1,\}/ /g')"
		[ -n "${ck0}" ] && s='4294967295 0'
		if [ "${csum}" = "${s}" ]; then
			t_echook "${tid}"
			check__runx=${DEVELDIFF}
		else
			ESTAT=1
			t_echoerr "${tid}: checksum mismatch (got ${csum})"
			check__bad=1 check__runx=1
		fi
	else
		ESTAT=1
		t_echoerr "${tid}: misses expected output file: ${f}"
		check__bad=1
	fi

	if [ -z "${check__bad}" ]; then
		TESTS_OK=$(add ${TESTS_OK} 1)
	else
		TESTS_FAILED=$(add ${TESTS_FAILED} 1)
	fi

	if [ -n "${CHECK}${RUN_TEST}" ]; then
		x="t.${TEST_NAME}-${tid}"
		# XXX docopy= and do-diff logic spoiled
		docopy=
		if [ -f "${f}" ]; then
			if [ -n "${RUN_TEST}" ]; then
				if [ -z "${ck0}" ]; then
					docopy=y
				elif [ -n "${check__bad}" ]; then
					docopy=y
				fi
			elif [ -n "${check__runx}${KEEP_DATA}" ]; then
				if [ -n "${ck0}" ] && [ -n "${check__runx}" ]; then
					docopy=y
				elif [ -n "${KEEP_DATA}${GIT_REPO}" ]; then
					docopy=y
				fi
			fi
			if [ -n "${docopy}" ]; then
				if [ "${RUN_TEST}${check__bad}" ]; then
					:
				elif [ -n "${KEEP_DATA}" ] && [ -s "${f}" ]; then
					:
				else
					docopy=
				fi
				[ -n "${docopy}" ] && ${cp} -f "${f}" ../"${x}"
			fi
		fi

		# An empty file is not present in [test-out];
		if [ -n "${ck0}" ]; then
			#assert -n docopy
			[ -n "${docopy}" ] && [ -n "${check__runx}" ] && [ -n "${GIT_REPO}" ] &&
				${cp} -f "${f}" ../"t.${TEST_NAME}-${tid}.diff"
			if [ -n "${ALL_TESTS_DUMPERR}" ]; then
				while read l; do
					printf 'ERROR-DIFF  %s\n' "${l}"
				done < "${f}"
			fi
		elif [ -n "${docopy}" ] && [ -n "${check__runx}" ] && [ -n "${GIT_REPO}" ] &&
				command -v git >/dev/null 2>&1 && command -v diff >/dev/null 2>&1; then
			y=test-out
			if (GIT_CONFIG=/dev/null git rev-parse --verify ${y}) >/dev/null 2>&1; then :; else
				y=refs/remotes/origin/test-out
				(GIT_CONFIG=/dev/null git rev-parse --verify ${y}) >/dev/null 2>&1 || y=
			fi
			if [ -n "${y}" ]; then
				if GIT_CONFIG=/dev/null git show "${y}":"${x}" > ../"${x}".old 2>/dev/null; then
					diff -ru ../"${x}".old ../"${x}" > ../"${x}".diff
					if [ ${?} -eq 0 ]; then
						#assert -n check__bad
						if [ -z "${TEST_NO_CLEANUP}${KEEP_DATA}" ]; then
							${rm} -f ../"${x}" ../"${x}".old ../"${x}".diff
						elif [ -z "${TEST_NO_CLEANUP}" ]; then
							${rm} -f ../"${x}".old ../"${x}".diff
						fi
					elif [ -n "${ALL_TESTS_DUMPERR}" ]; then
						while read l; do
							printf 'ERROR-DIFF  %s\n' "${l}"
						done < ../"${x}".diff
					fi
				else
					t_echo0err "${tid}: misses [test-out] template"
				fi
			fi
		fi
	fi

	if [ -n "${cke0}" ]; then
		eval $FILTER_ERR ${tid} "${E0}"
		docopy= csum="$(${cksum} < "${E0}" | ${sed} -e 's/[	 ]\{1,\}/ /g')"
		if [ "${csum}" != '4294967295 0' ]; then
			ESTAT=1
			t_echoerr "${tid}-err: checksum mismatch (got ${csum})"
			TESTS_PERFORMED=$(add ${TESTS_PERFORMED} 1)
			TESTS_FAILED=$(add ${TESTS_FAILED} 1)
			if [ -n "${CHECK}${RUN_TEST}" ]; then
				docopy=y
				if [ -n "${ALL_TESTS_DUMPERR}" ]; then
					while read l; do
						printf 'ERROR-DIFF  %s\n' "${l}"
					done < "${E0}"
				fi
			elif [ -n "${KEEP_DATA}" ]; then
				docopy=y
			fi
			[ -n "${docopy}" ] && ${cp} -f "${E0}" ../"t.${TEST_NAME}-${tid}-err"
		fi
	elif [ -n "${es}" ]; then
		eval $FILTER_ERR ${tid} "${EX}"
		ck_it '' '' 0 ${tid}-err - "${EX}" "${es}"
	fi
} #}}}

ck_ex0() {
	# $1=test name [$2=status]
	__qm__=${?}
	[ ${#} -gt 1 ] && __qm__=${2}

	TESTS_PERFORMED=$(add ${TESTS_PERFORMED} 1)

	if [ ${__qm__} -ne 0 ]; then
		ESTAT=1
		t_echoerr "${1}: unexpected non-0 exit status: ${__qm__}"
		TESTS_FAILED=$(add ${TESTS_FAILED} 1)
	else
		t_echook "${1}"
		TESTS_OK=$(add ${TESTS_OK} 1)
	fi
}

ck_exx() {
	# $1=test name [$2=status]
	__qm__=${?}
	[ ${#} -gt 1 ] && __qm__=${2}
	[ ${#} -gt 2 ] && __expect__=${3} || __expect__=

	TESTS_PERFORMED=$(add ${TESTS_PERFORMED} 1)

	if [ -n "${__expect__}" ]; then
		if [ ${__expect__} -ne ${__qm__} ]; then
			ESTAT=1
			t_echoerr "${1}: unexpected exit status: ${__qm__} != ${__expected__}"
			TESTS_FAILED=$(add ${TESTS_FAILED} 1)
			return
		fi
	elif [ ${__qm__} -eq 0 ]; then
		ESTAT=1
		t_echoerr "${1}: unexpected 0 exit status: ${__qm__}"
		TESTS_FAILED=$(add ${TESTS_FAILED} 1)
		return
	fi

	t_echook "${1}"
	TESTS_OK=$(add ${TESTS_OK} 1)
}

filter_err_sani() {
	__tid__=${1} __f__=${2}
	${sed} -e '
		/^reproducible_build: /bp
		w '"${__f__}"'.sani
		d
		:p
		' < "${__f__}" > "${__f__}".sed
	${mv} "${__f__}".sed "${__f__}"

	if [ -f "${__f__}.sani" ]; then
		if [ -s "${__f__}.sani" ]; then # xxx ..yes?
			echo "${TEST_NAME}: ${__tid__}:" >> ../t.SANI
			${cat} "${__f__}.sani" >> ../t.SANI
		fi
		${rm} -f "${__f__}.sani"
	fi
}
#}}}
#}}}

# Absolute Basics {{{
t_eval() { #{{{
	t_prolog "${@}"

	<<- '__EOT' ${MAILX} ${ARGS} > ./t1 2>${E0}
se i=du
echo "1:"
ec "$i"
ec '$i'
eval ec '"$i"'
ec "2:"
ec "\"'$i'\""
eval ec "\"'$i'\""
eval eval ec "\"'$i'\""
eval eval eval eval ec "\"'$i'\""
	__EOT

	cke0 1 0 ./t1 '847277817 33'

	t_epilog "${@}"
} #}}}

t_call_xcall() { #{{{
	t_prolog "${@}"

	#{{{
# proof ({{{
#one() {
#	echo "one<\$0>: $#: $*"
#}
#two() {
#	echo "two<\$0>: $#: $*"
#	one "$@"
#}
#three() {
#	echo "three<\$0>: $#: 1=$1, 2=$2, 3=$3, $*"
#	two "$@"
#}
#four() {
#	echo "four<\$0>: $#: 1=$1, 2=$2, 3=$3, $*"
#	three "$@${@}"${@}
#}
#one
#one 1
#one 1 2
#one 1 2 3
#two
#two a
#two a b
#two a b c
#three
#three not
#three not my
#three not my love
#four
#four $
#four $ i
#four 'my ty' she
#}}}
	<< '__EOT' ${MAILX} ${ARGS} > ./t1 2>${E0}
define one {
	ec "one<$0>: $#: $*"
}
define two {
	ec "two<$0>: $#: $*"
	call one "$@"
}
define three {
	ec "three<$0>: $#: 1=$1, 2=$2, 3=$3, $*"
	call two "$@"
}
define four {
	ec "four<$0>: $#: 1=$1, 2=$2, 3=$3, $*"
	call three "$@${@}"${@}
}
call one
call one 1
call one 1 2
call one 1 2 3
call two
call two a
call two a b
call two a b c
call three
call three not
call three not my
call three not my love
call four
call four $
call four $ i
call four 'my ty' she
__EOT
	#}}}
	cke0 1 0 ./t1 '468145947 967'

	#{{{
# proof ({{{
#y() {
#	echo ".. $#,1=$1,2=$2,3=$3,4=$4,5=$5,6=$6,7=$7,8=$8,9=$9,"
#}
#x() {
#	echo "$#,1=$1,2=$2,3=$3,4=$4,5=$5,6=$6,7=$7,8=$8,9=$9,"
#	y "$@$@"$@
#	y "$*$*"$*
#}
#i='ja "da du $j" ich' j=recur
#
#echo =1=
#x ja "da du $j" ich
#x ja:"da du $j":ich
#x $i
#x "$i"
#eval x $i
#eval x "$i"
#x ''
#eval x ''
#echo =2=
#IFS=:; x ja "da du $j" ich; unset IFS
#IFS=:; x ja:"da du $j":ich; unset IFS
#IFS=:; x $i; unset IFS
#IFS=:; x "$i"; unset IFS
#IFS=:; eval x $i; unset IFS
#IFS=:; eval x "$i"; unset IFS
#IFS=:; x ''; unset IFS
#IFS=:; eval x ''; unset IFS
#echo =3=
#IFS=': '; x ja "da du $j" ich; unset IFS
#IFS=': '; x ja:"da du $j":ich; unset IFS
#IFS=': '; x $i; unset IFS
#IFS=': '; x "$i"; unset IFS
#IFS=': '; eval x $i; unset IFS
#IFS=': '; eval x "$i"; unset IFS
#IFS=': '; x ''; unset IFS
#IFS=': '; eval x ''; unset IFS
#echo =4=
#i=
#x $i
#x "$i"
#eval x $i
#eval x "$i"
#echo =5=
#y :: :: :
#IFS=:;y :: :: :;unset IFS
#IFS=:;y :: :a: :;unset IFS
#IFS=:\ ;y :: :a: :;unset IFS
##exit
#eval y :: :: :
#IFS=:;eval y :: :: :;unset IFS
#IFS=:;eval y :: :a: :;unset IFS
#IFS=:\ ;eval y :: :a: :;unset IFS
#}}}
	<< '__EOT' ${MAILX} ${ARGS} > ./t2 2>${E0}
define y {
	ec ".. $#,1=$1,2=$2,3=$3,4=$4,5=$5,6=$6,7=$7,8=$8,9=$9,"
}
define x {
	ec "$#,1=$1,2=$2,3=$3,4=$4,5=$5,6=$6,7=$7,8=$8,9=$9,"
	call y "$@$@"$@
	xcall y "$*$*"$*
}
se i='ja "da du $j" ich' j=recur

ec =1=
call x ja "da du $j" ich
call x ja:"da du $j":ich
call x $i
call x "$i"
eval call x $i
eval call x "$i"
call x ''
eval call x ''
ec =2=
se ifs=:; call x ja "da du $j" ich; uns ifs
se ifs=:; call x ja:"da du $j":ich; uns ifs
se ifs=:; call x $i; uns ifs
se ifs=:; call x "$i"; uns ifs
se ifs=:; eval call x $i; uns ifs
se ifs=:; eval call x "$i"; uns ifs
se ifs=:; call x ''; uns ifs
se ifs=:; eval call x ''; uns ifs
ec =3=
se ifs=': '; call x ja "da du $j" ich; uns ifs
se ifs=': '; call x ja:"da du $j":ich; uns ifs
se ifs=': '; call x $i; uns ifs
se ifs=': '; call x "$i"; uns ifs
se ifs=': '; eval call x $i; uns ifs
se ifs=': '; eval call x "$i"; uns ifs
se ifs=': '; call x ''; uns ifs
se ifs=': '; eval call x ''; uns ifs
ec =4=
se i=
call x $i
call x "$i"
eval call x $i
eval call x "$i"
ec =5=
call y :: :: :
se ifs=:;call y :: :: :;unset ifs
se ifs=:;call y :: :a: :;unset ifs
se ifs=:\ ;call y :: :a: :;unset ifs
eval call y :: :: :
se ifs=:;eval call y :: :: :;unset ifs
se ifs=:;eval call y :: :a: :;unset ifs
se ifs=:\ ;eval call y :: :a: :;unset ifs
__EOT
	#}}}
	cke0 2 0 ./t2 '2443250563 5036'

	# identical to t_vpospar:ifs-basic-split, but *without* pospar (and =X= part) {{{
# proof ({{{
#a() {
#	b() { echo "b=$# 1<$1> 2<$2> 3<$3> 4<$4> 5<$5>"; }
#	set -- "$@"
#	echo $#
#	echo ,$1,$2,$3,$4,; b ,$1,$2,$3,$4,
#	echo ,$1$2$3$4,; b ,$1$2$3$4,
#	echo $1$2$3$4; b $1$2$3$4
#	echo ",$1,$2,$3,$4,"; b ",$1,$2,$3,$4,"
#	echo ",$1$2$3$4,"; b ",$1$2$3$4,"
#	echo "$1$2$3$4"; b "$1$2$3$4"
#	(IFS=:; echo $1$2$3$4; b $1$2$3$4)
#	(IFS=:; echo ,$1$2$3$4,; b ,$1$2$3$4,)
#	(IFS=; echo $1$2$3$4; b $1$2$3$4)
#	(IFS=; echo ,$1$2$3$4,; b ,$1$2$3$4,)
#	echo ,$*,; b ,$*,
#	echo $*; b $*
#	echo ",$*,"; b ",$*,"
#	echo "$*"; b "$*"
#	(IFS=:; echo ,$*,; b ,$*,)
#	(IFS=:; echo $*; b $*)
#	(IFS=:; echo ",$*,"; b ",$*,")
#	(IFS=:; echo "$*"; b "$*")
#	(IFS=; echo ,$*,; b ,$*,)
#	(IFS=; echo $*; b $*)
#	(IFS=; echo ",$*,"; b ",$*,")
#	(IFS=; echo "$*"; b "$*")
#}
#echo =1=
#a '  abc' 'def  ' '   ' geh
#echo =2=
#a '  ' '' '   ' '		'
#echo =3=
#a '' '' '' ''
#echo =4=
#a '' '' '' '' '' ''
#echo =5=
#a '' '' abc '' '' ''
#echo =6=
#a a '' b '' c
#echo =X=
#b hey, "'you    ", world!
#IFS=\';b hey, "'you    ", world!;unset IFS
#IFS=$',\t';b hey, "'you    ", world!;unset IFS
#a hey, ":you    ", world!
#}}}
	<< '__EOT' ${MAILX} ${ARGS} > ./tifs-basic-split 2>${E0}
commandali b call b
define b {
	ec "b=$# 1<$1> 2<$2> 3<$3> 4<$4> 5<$5>"
}
define a {
	ec $#
	ec ,$1,$2,$3,$4,; b ,$1,$2,$3,$4,
	ec ,$1$2$3$4,; b ,$1$2$3$4,
	ec $1$2$3$4; b $1$2$3$4
	ec ",$1,$2,$3,$4,"; b ",$1,$2,$3,$4,"
	ec ",$1$2$3$4,"; b ",$1$2$3$4,"
	ec "$1$2$3$4"; b "$1$2$3$4"
	se ifs=:; ec $1$2$3$4; b $1$2$3$4; uns ifs
	se ifs=:; ec ,$1$2$3$4,; b ,$1$2$3$4,; uns ifs
	se ifs=; ec $1$2$3$4; b $1$2$3$4; uns ifs
	se ifs=; ec ,$1$2$3$4,; b ,$1$2$3$4,; uns ifs
	ec ,$*,; b ,$*,
	ec $*; b $*
	ec ",$*,"; b ",$*,"
	ec "$*"; b "$*"
	se ifs=:; ec ,$*,; b ,$*,; uns ifs
	se ifs=:; ec $*; b $*; uns ifs
	se ifs=:; ec ",$*,"; b ",$*,"; uns ifs
	se ifs=:; ec "$*"; b "$*"; uns ifs
	se ifs=; ec ,$*,; b ,$*,; uns ifs
	se ifs=; ec $*; b $*; uns ifs
	se ifs=; ec ",$*,"; b ",$*,"; uns ifs
	se ifs=; ec "$*"; b "$*"; uns ifs
}
ec =1=
call a '  abc' 'def  ' '   ' geh
ec =2=
call a '  ' '' '   ' '		'
ec =3=
call a '' '' '' ''
ec =4=
call a '' '' '' '' '' ''
ec =5=
call a '' '' abc '' '' ''
ec =6=
call a a '' b '' c
ec =X=
b hey, "'you    ", world!
se ifs=\';b hey, "'you    ", world!;uns ifs
se ifs=$',\t';b hey, "'you    ", world!;uns ifs
call a hey, ":you    ", world!
__EOT
	#}}}
	cke0 ifs-basic-split 0 ./tifs-basic-split '4253125034 6649'

	# identical to t_vpospar:ifs-posix-split, but *without* pospar  (=X= part differs) {{{
# proof ({{{
#a() {
#	b() { echo "b=$# 1<$1> 2<$2> 3<$3> 4<$4> 5<$5>"; }
#	echo $#
#	echo ,$1,$2,$3,$4,$5,; b ,$1,$2,$3,$4,$5,
#}
#set -- a b: c
#echo =1=
#a $*
#echo =2=
#IFS='=: '; a $*; unset IFS
##
#set -- a: b: c:
#echo =3=
#a $*
#echo =4=
#IFS='=: '; a $*; unset IFS
#}}}
	<< '__EOT' ${MAILX} ${ARGS} > ./tifs-posix-split 2>${E0}
commandali b call b
define b {
	ec "b=$# 1<$1> 2<$2> 3<$3> 4<$4> 5<$5>"
}
define a {
	ec $#
	ec ,$1,$2,$3,$4,$5,; b ,$1,$2,$3,$4,$5,
}
vpospar se a b: c
ec =1=
call a $*
ec =2=
se ifs='=: '; call a $*; uns ifs
#
vpospar se a: b: c:
ec =3=
call a $*
ec =4=
se ifs'=: '; call a $*; uns ifs
#
se posix
vpospar se a b: c
ec =5=
call a $*
ec =6=
se ifs='=: '; call a $*; uns ifs
#
vpospar se a: b: c:
ec =7=
call a $*
ec =8=
se ifs'=: '; call a $*; uns ifs
#
ec =X=
uns posix
vpospar se a= a; call b $*; se ifs=':= '; call b $*; uns ifs
vpospar se a= a; call b $*; se ifs=':= ' posix; call b $*; uns ifs posix
__EOT
	#}}}
	cke0 ifs-posix-split 0 ./tifs-posix-split '3899378142 518'

	t_epilog "${@}"
} #}}}

t_X_Y_opt_input_go_stack() { #{{{
	t_prolog "${@}"

	#{{{
	${cat} << '__EOT' > ./t.rc
ec 1
define mac0 {
	ec mac0-1 via1 "$0"
}
call mac0
ec 2
source '\
	echo "define mac1 {";\
	echo "  ec mac1-1 via1 \"\$0\"";\
	echo "  call mac0";\
	echo "  ec mac1-2";\
	echo "  call mac2";\
	echo "  ec mac1-3";\
	echo "}";\
	echo "ec 1-1";\
	echo "define mac2 {";\
	echo "  ec mac2-1 via1 \"\$0\"";\
	echo "  call mac0";\
	echo "  ec mac2-2";\
	echo "}";\
	echo "ec 1-2";\
	echo "call mac1";\
	echo "ec 1-3";\
	echo "source \"\
		echo ec 1-1-1 via1 \\\"\$0\\\";\
		echo call mac0;\
		echo ec 1-1-2;\
	| \"";\
	echo "ec 1-4";\
| '
ec 3
call mac2
ec 4
undefine *
__EOT
	#}}}

	# The -X option supports multiline arguments, and those can internally use
	# reverse solidus newline escaping.  And all -X options are joined...
	#{{{
	APO=\'
	< ./t.rc ${MAILX} ${ARGS} \
		-X 'e\' \
		-X ' c\' \
		-X ' h\' \
		-X ' o \' \
		-X 1 \
		-X'
	define mac0 {
		ec mac0-1 via2 "$0"
	}
	call mac0
	ec 2
	' \
		-X'
	source '${APO}'\
		echo "define mac1 {";\
		echo "  ec mac1-1 via2 \"\$0\"";\
		echo "  call mac0";\
		echo "  ec mac1-2";\
		echo "  call mac2";\
		echo "  ec mac1-3";\
		echo "}";\
		echo "ec 1-1";\
		echo "define mac2 {";\
		echo "  ec \"mac2-1 via2 \$0\"";\
		echo "  call mac0";\
		echo "  ec mac2-2";\
		echo "}";\
		echo "ec 1-2";\
		echo "call mac1";\
		echo "ec 1-3";\
		echo "source \"\
			echo ec 1-1-1 via2 \\\"\$0\\\";\
			echo call mac0;\
			echo ec 1-1-2;\
		| \"";\
		echo "echo 1-4";\
	| '${APO}'
	ec 3
	' \
		-X'
	call mac2
	ec 4
	undefine *
	' > ./t1 2>${E0}
	#}}}
	cke0 1 0 ./t1 '1786542668 416'

	# The -Y option supports multiline arguments, and those can internally use
	# reverse solidus newline escaping.
	#{{{
	APO=\'
	< ./t.rc ${MAILX} ${ARGS} \
		-X 'ec FIRST_X' \
		-X 'ec SECOND_X' \
		-Y 'e\' \
		-Y ' c\' \
		-Y ' h\' \
		-Y ' 	 o \' \
		-Y 1 \
		-Y'
	define mac0 {
		ec mac0-1 via2 $0
	}
	call mac0
	ec 2
	' \
		-Y'
	source '${APO}'\
		echo "define mac1 {";\
		echo "  ec mac1-1 via2 \$0";\
		echo "  call mac0";\
		echo "  ec mac1-2";\
		echo "  call mac2";\
		echo "  ec mac1-3";\
		echo "}";\
		echo "ec 1-1";\
		echo "define mac2 {";\
		echo "  ec mac2-1 via2 \$0";\
		echo "  call mac0";\
		echo "  ec mac2-2";\
		echo "}";\
		echo "ec 1-2";\
		echo "call mac1";\
		echo "ec 1-3";\
		echo "source \"\
			echo ec 1-1-1 via2 \\\"\$0\\\";\
			echo call mac0;\
			echo ec 1-1-2;\
		| \"";\
		echo "ec 1-4";\
	| '${APO}'
	ec 3
	' \
		-Y'
	call mac2
	ec 4
	undefine *
	' \
		-Y 'echo LAST_Y' > ./t2 2>${E0}
	#}}}
	cke0 2 0 ./t2 '3318600720 436'

	# Compose mode, too!
	</dev/null ${MAILX} ${ARGS} \
		-X 'echo X before compose mode' \
		-Y '~s Subject via -Y' \
		-Y 'Body via -Y' -. ./t.mbox > ./t4 2>${E0}
	ck 3 0 ./t.mbox '264636255 125'
	cke0 4 - ./t4 '467429373 22'

	<<-_EOT ${MAILX} ${ARGS} -t \
		-X 'echo X before compose mode' \
		-Y '~s Subject via -Y' \
		-Y 'Additional body via -Y' -. ./t.mbox > ./t6 2>${E0}
	from: heya@exam.ple
	subject:diet not to be seen!

	this body via -t.
	_EOT
	ck 5 0 ./t.mbox '641630721 321'
	cke0 6 - ./t6 '467429373 22'

	#
	printf 'this body via stdin pipe.\n' | ${MAILX} ${NOBATCH_ARGS} \
		-X 'echo X before compose mode' \
		-Y '~s Subject via -Y (not!)' \
		-Y 'Additional body via -Y, nobatch mode' -. ./t.mbox > ./t8 2>${E0}
	ck 7 0 ./t.mbox '3953748270 498'
	cke0 8 - ./t8 '467429373 22'

	printf 'this body via stdin pipe.\n' | ${MAILX} ${ARGS} \
		-X 'echo X before compose mode' \
		-Y '~s Subject via -Y' \
		-Y 'Additional body via -Y, batch mode' -. ./t.mbox > ./t10 2>${E0}
	ck 9 0 ./t.mbox '2012913894 672'
	cke0 10 - ./t10 '467429373 22'

	# Test for [8412796a] (n_cmd_arg_parse(): FIX token error -> crash, e.g.
	# "-RX 'bind;echo $?' -Xx".., 2018-08-02)
	${MAILX} ${ARGS} -RX'call;ec "$?"' -Xx > ./tcmdline 2>${E0}
	${MAILX} ${ARGS} -RX'call ;ec "$?"' -Xx >> ./tcmdline 2>>${E0}
	${MAILX} ${ARGS} -RX'call	;ec "$?"' -Xx >> ./tcmdline 2>>${E0}
	${MAILX} ${ARGS} -RX'call		 ;echo "$?"' -Xx >> ./tcmdline 2>>${E0}
	cke0 cmdline 0 ./tcmdline '1867586969 8'

	#{{{ Recursion via `source'
	${cat} > ./t11-1.rc <<- '_EOT';\
		${cat} > ./t11-2.rc << '_EOT';\
		${cat} > ./t11-3.rc << '_EOT';\
		${cat} > ./t11-4.rc << '_EOT'
define r1 {
	ec "r1: $*"
	source ./t11-2.rc
	eval "$1" r2 "$@"
}
_EOT
define r2 {
	ec "r2: $*"
	source ./t11-3.rc
	eval "$1" r3 "$@"
}
_EOT
define r3 {
	ec "r3: $*"
	source ./t11-4.rc
	eval "$1" r4 "$@"
}
_EOT
define r4 {
	ec "r4: $*"
}
_EOT

	<< '__EOT' ${MAILX} ${ARGS} > ./t11 2>${E0}
ec "round 1: call"
source ./t11-1.rc
call r1 call
ec 'round 2: xcall'
source ./t11-1.rc
call r1 xcall
ec 'alive and well'
__EOT
	#}}}
	cke0 11 0 ./t11 '2740730424 120'

	t_epilog "${@}"
} #}}}

t_more_source_go_stack() { #{{{
	t_prolog "$@"

	# (in-account, in-folder-hook impossible in past, but now!)
	gm sub s1 to 1 from 1 body b1 > ./tx.mbox
	gm sub s2 to 1 from 1 body b2 > ./ty.mbox

	$cat >> ./tx.rc <<'_EOT'; $cat >> ./ty.rc <<'_EOT'
define ad {
	ec ">ad $#: $*"
	source 'echo ec ecsrc|'
	source ./ty.rc
	ec "<ad $#: $*"
}
account ad {
	se inbox=./tx.mbox
	xcall ad acc
}
define ome {
	ec ">ome $#: $1: $mailbox-display,$mailbox-basename,<$mailbox-read-only>"
	if $1 == open
		call ad ome
	end
	ec "<ome"
}
se on-mailbox-event=ome
if $x =% ad; account ad; end
_EOT
ec ty.rc
_EOT

	</dev/null MAILRC=./tx.rc $MAILX $ARGS -:u -Sheader -A ad -Yx > ./t1-1 2>$E0
	cke0 1-1 0 ./t1-1 '1161791901 211'
	</dev/null MAILRC=./tx.rc $MAILX $ARGS -:u -Sheader -A ad > ./t1-2 2>$E0
	cke0 1-2 0 ./t1-2 '693531161 276'
	</dev/null MAILRC=./tx.rc $MAILX $ARGS -:u -Sheader -S x=ad -A ad -Yx > ./t1-3 2>$EX
	cke0 1-3 0 ./t1-3 '1908918706 214'
	</dev/null MAILRC=./tx.rc $MAILX $ARGS -:u -Sheader -S x=ad -A ad > ./t1-4 2>$EX
	cke0 1-4 0 ./t1-4 '422974811 279'

	</dev/null MAILRC=./tx.rc $MAILX $ARGS -:u -Sheader -Y 'account ad' -Yx > ./t2-1 2>$E0
	cke0 2-1 0 ./t2-1 '1705617363 244'
	</dev/null MAILRC=./tx.rc $MAILX $ARGS -:u -Sheader -Y 'acc ad' > ./t2-2 2>$E0
	cke0 2-2 0 ./t2-2 '1264454551 309'
	</dev/null MAILRC=./tx.rc $MAILX $ARGS -:u -Sheader -Y 'acc ad' -Yx -f ty.mbox > ./t2-3 2>$E0
	cke0 2-3 0 ./t2-3 '1095948700 447'
	</dev/null MAILRC=./tx.rc $MAILX $ARGS -:u -Sheader -Y 'acc ad' -f ty.mbox > ./t2-4 2>$E0
	cke0 2-4 0 ./t2-4 '2435929601 498'
	</dev/null MAILRC=./tx.rc $MAILX $ARGS -:u -Sheader -S x=ad -Y 'acc ad' -Yx > ./t2-5 2>$EX
	ck 2-5 0 ./t2-5 '1908918706 214' '849946118 56'
	</dev/null MAILRC=./tx.rc $MAILX $ARGS -:u -Sheader -S x=ad -Y 'acc ad' > ./t2-6 2>$EX
	ck 2-6 0 ./t2-6 '422974811 279' '849946118 56'

	</dev/null MAILRC=./tx.rc $MAILX $ARGS -:u -Sheader -A ad -Y 'acc ad' -Yx > ./t3-1 2>$EX
	ck 3-1 0 ./t3-1 '1908918706 214' '849946118 56'
	</dev/null MAILRC=./tx.rc $MAILX $ARGS -:u -Sheader -A ad -Y 'acc ad' > ./t3-2 2>$EX
	ck 3-2 0 ./t3-2 '422974811 279' '849946118 56'
	</dev/null MAILRC=./tx.rc $MAILX $ARGS -:u -Sheader -S x=ad -A ad -Y 'acc ad' -Yx > ./t3-3 2>$EX
	ck 3-3 0 ./t3-3 '1908918706 214' '849946118 56'
	</dev/null MAILRC=./tx.rc $MAILX $ARGS -:u -Sheader -S x=ad -A ad -Y 'acc ad' > ./t3-4 2>$EX
	ck 3-4 0 ./t3-2 '422974811 279' '849946118 56'

	</dev/null $MAILX $ARGS -:/ -Sheader -Y 'source ./tx.rc' -Y 'acc ad' -Yx > ./t4-1 2>$E0
	cke0 4-1 0 ./t4-1 '1705617363 244'
	</dev/null $MAILX $ARGS -:/ -Sheader -Y 'source ./tx.rc' -Y 'acc ad' > ./t4-2 2>$E0
	cke0 4-2 0 ./t4-2 '1264454551 309'
	</dev/null $MAILX $ARGS -:/ -Sheader -S x=ad -Y 'source ./tx.rc' -Y 'acc ad' -Yx > ./t4-3 2>$EX
	ck 4-3 0 ./t4-3 '1705617363 244' '849946118 56'
	</dev/null $MAILX $ARGS -:/ -Sheader -S x=ad -Y 'source ./tx.rc' -Y 'acc ad' > ./t4-4 2>$EX
	ck 4-4 0 ./t4-4 '1264454551 309' '849946118 56'

	</dev/null MAILRC=./tx.rc $MAILX $ARGS -:u -Sheader -A ad -Xx > ./t5-1 2>$E0
	cke0 5-1 0 ./t5-1 '2921315483 34'
	</dev/null MAILRC=./tx.rc $MAILX $ARGS -:u -Sheader -S x=ad -A ad -Xx > ./t5-2 2>$EX
	cke0 5-2 0 ./t5-2 '2921315483 34'

	</dev/null MAILRC=./tx.rc $MAILX $ARGS -R -:u -Sheader -S x=ad -A ad -f ty.mbox > ./t6-1 2>$EX
	cke0 6-1 0 ./t6-1 '3771120403 267'

	t_epilog "$@"
} #}}}

t_X_errexit() { #{{{
	t_prolog "$@"

	$cat << '__EOT' > ./t.rc
ec one
echoe pre
echos nono
echoe post
ec two
__EOT

	</dev/null $MAILX $ARGS -X'ec one' -X' echos nono ' -X'ec two' > ./t1 2>$EX
	ck 1 0 ./t1 '3865817952 8' '681325307 43'

	</dev/null $MAILX $ARGS -X'source ./t.rc' > ./t2 2>$EX
	ck 2 0 ./t2 '3865817952 8' '2734035291 92'

	</dev/null MAILRC=./t.rc $MAILX $ARGS -:u > ./t3 2>$EX
	ck 3 0 ./t3 '3865817952 8' '2734035291 92'

	##

	</dev/null $MAILX $ARGS -Serrexit -X'ec one' -X' echos nono ' -X'ec two' > ./t4 2>$EX
	ck 4 1 ./t4 '815791956 4' '681325307 43'

	</dev/null $MAILX $ARGS -X'source ./t.rc' -Serrexit > ./t5 2>$EX
	ck 5 1 ./t5 '815791956 4' '4049990069 67'

	</dev/null MAILRC=./t.rc $MAILX $ARGS -:u -Serrexit > ./t6 2>$EX
	ck 6 1 ./t6 '815791956 4' '2310462538 182'

	</dev/null MAILRC=./t.rc $MAILX $ARGS -:u -Sposix > ./t7 2>$EX
	ck 7 1 ./t7 '815791956 4' '2310462538 182'

	## Repeat 4-7 with ignerr set

	$sed -e 's/^echos /ignerr echos /' < ./t.rc > ./t2.rc

	</dev/null $MAILX $ARGS -Serrexit -X'ec one' -X'ignerr echos nono ' -X'ec two' > ./t8 2>$EX
	ck 8 0 ./t8 '3865817952 8' '681325307 43'

	</dev/null $MAILX $ARGS -X'source ./t2.rc' -Serrexit > ./t9 2>$EX
	ck 9 0 ./t9 '3865817952 8' '2734035291 92'

	</dev/null MAILRC=./t2.rc $MAILX $ARGS -:u -Serrexit > ./t10 2>$EX
	ck 10 0 ./t10 '3865817952 8' '2734035291 92'

	</dev/null MAILRC=./t2.rc $MAILX $ARGS -:u -Sposix > ./t11 2>$EX
	ck 11 0 ./t11 '3865817952 8' '2734035291 92'

	$cat << '__EOT' > ./t12.rc
define x {
	eval se "$xarg"
	echoe pre
	echoes t
	echoe post
	retu 0
}
__EOT

	<< '__EOT' $MAILX $ARGS -Sxarg=errexit > ./t12 2>$EX
source ./t12.rc
call x
ec au
__EOT
	ck0 12 1 ./t12 '116615032 68'

	<< '__EOT' $MAILX $ARGS -Sxarg=errexit > ./t13 2>$EX
source ./t12.rc
se o=k
call x
ec au
__EOT
	ck0 13 1 ./t13 '116615032 68'

	<< '__EOT' $MAILX $ARGS -Sxarg=i > ./t14 2>$EX
source ./t12.rc
se o=k
call x
ec au
__EOT
	ck 14 0 ./t14 '1772040099 3' '515198292 93'

	<< '__EOT' $MAILX $ARGS > ./t15 2>$EX
ec 0
ec 1;=99;ec 2
ec 3;ignerr =99;ec 4
=99;ec 6
ignerr =99;ec 7
se errexit
ec 8;ignerr =99;ec 9
ec 10;=99;ec 11
ec 12
__EOT
	ck 15 1 ./t15 '382798677 17' '2890782989 391'

	t_epilog "$@"
} #}}}

t_Y_errexit() { #{{{
	t_prolog "${@}"

	${cat} <<- '__EOT' > ./t.rc
	ec one
	echoerr pre
	echos nono
	echoerr post
	ec two
	__EOT

	</dev/null ${MAILX} ${ARGS} -Y'ec one' -Y' echos nono ' -Y'ec two' > ./t1 2>${EX}
	ck 1 0 ./t1 '3865817952 8' '681325307 43'

	</dev/null ${MAILX} ${ARGS} -Y'source ./t.rc' > ./t2 2>${EX}
	ck 2 0 ./t2 '3865817952 8' '2734035291 92'

	##

	</dev/null ${MAILX} ${ARGS} -Serrexit -Y'ec one' -Y' echos nono ' -Y'ec two' > ./t3 2>${EX}
	ck 3 1 ./t3 '815791956 4' '681325307 43'

	</dev/null ${MAILX} ${ARGS} -Y'source ./t.rc' -Serrexit > ./t4 2>${EX}
	ck 4 1 ./t4 '815791956 4' '4049990069 67'

	## Repeat 3-4 with ignerr set

	${sed} -e 's/^echos /ignerr echos /' < ./t.rc > ./t2.rc

	</dev/null ${MAILX} ${ARGS} -Serrexit -Y'ec one' -Y'ignerr echos nono ' -Y'ec two' > ./t5 2>${EX}
	ck 5 0 ./t5 '3865817952 8' '681325307 43'

	</dev/null ${MAILX} ${ARGS} -Y'source ./t2.rc' -Serrexit > ./t6 2>${EX}
	ck 6 0 ./t6 '3865817952 8' '2734035291 92'

	t_epilog "${@}"
} #}}}

t_S_freeze() { #{{{
	t_prolog "${@}"

	# Test basic assumption
	</dev/null MAILRC="${BODY}" ${MAILX} ${ARGS} \
		-X'ec "asksub<$asksub> dietcurd<$dietcurd>"' \
		-Xx > ./t1 2>${E0}
	cke0 1 0 ./t1 '270686329 21'

	#
	echo 'ec "asksub<$asksub>"; se asksub; ec "asksub<$asksub>"' > "${BODY}"
	</dev/null MAILRC="${BODY}" ${MAILX} ${ARGS} -:u \
		-Snoasksub -Sasksub -Snoasksub \
		-X'ec "asksub<$asksub>"' -X'se asksub' -X'ec "asksub<$asksub>"' \
		-Xx > ./t2 2>${E0}
	cke0 2 0 ./t2 '3182942628 37'

	# freeze beats MAILRC, -X beats freeze
	echo 'ec "asksub<$asksub>"; uns asksub; ec "asksub<$asksub>"' > "${BODY}"
	</dev/null MAILRC="${BODY}" ${MAILX} ${ARGS} -:u \
		-Snoasksub -Sasksub \
		-X'ec "asksub<$asksub>"' -X'uns asksub' -X'ec "asksub<$asksub>"' \
		-Xx > ./t3 2>${E0}
	cke0 3 0 ./t3 '2006554293 39'

	#
	echo 'ec "dietcurd<$dietcurd>"; se dietcurd=cherry; ec "dietcurd<$dietcurd>"' > "${BODY}"
	</dev/null MAILRC="${BODY}" ${MAILX} ${ARGS} -:u \
		-Sdietcurd=strawberry -Snodietcurd -Sdietcurd=vanilla \
		-X'ec "dietcurd<$dietcurd>"' -X'uns dietcurd' \
			-X'ec "dietcurd<$dietcurd>"' \
		-Xx > ./t4 2>${E0}
	cke0 4 0 ./t4 '1985768109 65'

	echo 'ec "dietcurd<$dietcurd>"; uns dietcurd; ec "dietcurd<$dietcurd>"' > ./t.rc
	</dev/null MAILRC=./t.rc ${MAILX} ${ARGS} -:u \
		-Sdietcurd=strawberry -Snodietcurd \
		-X'ec "dietcurd<$dietcurd>"' -X'se dietcurd=vanilla' \
			-X'ec "dietcurd<$dietcurd>"' \
		-Xx > ./t5 2>${E0}
	cke0 5 0 ./t5 '151574279 51'

	${cat} << '__EOT' > ./t.rc
!echo "shell says _S_MAILX_TEST<$_S_MAILX_TEST>"
ec "_S_MAILX_TEST<$_S_MAILX_TEST>"
!echo "shell says _S_MAILX_TEST<$_S_MAILX_TEST>"
se _S_MAILX_TEST=cherry
!echo "shell says _S_MAILX_TEST<$_S_MAILX_TEST>"
ec "_S_MAILX_TEST<$_S_MAILX_TEST>"
!echo "shell says _S_MAILX_TEST<$_S_MAILX_TEST>"
__EOT

	</dev/null MAILRC=./t.rc ${MAILX} ${ARGS} -:u \
		-S_S_MAILX_TEST=strawberry -Sno_S_MAILX_TEST -S_S_MAILX_TEST=vanilla \
		-X'ec "mail<$_S_MAILX_TEST>"' -X'uns _S_MAILX_TEST' \
		-X'!echo "shell says _S_MAILX_TEST<$_S_MAILX_TEST>"' \
		-X'ec "_S_MAILX_TEST<$_S_MAILX_TEST>"' \
		-Xx > ./t6 2>${E0}
	cke0 6 0 ./t6 '3512312216 239'

	${cat} << '__EOT' > ./t.rc
!echo "shell says _S_MAILX_TEST<$_S_MAILX_TEST>"
ec "_S_MAILX_TEST<$_S_MAILX_TEST>"
!echo "shell says _S_MAILX_TEST<$_S_MAILX_TEST>"
se "_S_MAILX_TEST=cherry"
!echo "shell says _S_MAILX_TEST<$_S_MAILX_TEST>"
ec "_S_MAILX_TEST<$_S_MAILX_TEST>"
!echo "shell says _S_MAILX_TEST<$_S_MAILX_TEST>"
__EOT

	</dev/null MAILRC=./t.rc ${MAILX} ${ARGS} -:u \
		-S_S_MAILX_TEST=strawberry -Sno_S_MAILX_TEST \
		-X'ec "_S_MAILX_TEST<$_S_MAILX_TEST>"' -X'se _S_MAILX_TEST=vanilla' \
		-X'!echo "shell says _S_MAILX_TEST<$_S_MAILX_TEST>"' \
		-X'ec "_S_MAILX_TEST<$_S_MAILX_TEST>"' \
		-Xx > ./t7 2>${E0}
	cke0 7 0 ./t7 '167059161 213'

	t_epilog "${@}"
} #}}}

t_f_batch_order() { #{{{
	t_prolog "${@}"

	gm sub f-batch-order > ./t.mbox

	# This would exit 64 (EX_USAGE) from ? to [fbddb3b3] (FIX: -f: add
	# n_PO_f_FLAG to avoid that command line order matters)
	</dev/null ${MAILX} ${NOBATCH_ARGS} -R -f -# -Y 'echo du;h;echo da;x' ./t.mbox > ./t1 2>${E0}
	cke0 1 0 ./t1 '1690247457 86'

	# And this always worked (hopefully)
	</dev/null ${MAILX} ${NOBATCH_ARGS} -R -# -f -Y 'echo du;h;echo da;x' ./t.mbox > ./t2 2>${E0}
	cke0 2 0 ./t2 '1690247457 86'

	t_epilog "${@}"
} #}}}

t_input_inject_semicolon_seq() { #{{{
	t_prolog "${@}"

	#{{{
	<< '__EOT' ${MAILX} ${ARGS} > ./t1 2>${E0}
define mydeepmac {
	;;;echon '(mydeepmac)';;;
}
define mymac {
	echon this_is_mymac;;;;;;call mydeepmac;echon ';';
}
echon one';';call mymac;echon two";";;;call mymac;ec three$';';
define mymac {
	echon this_is_mymac;call mydeepmac;;;echon ,TOO'!;';
}
echon one';';call mymac;echon two";";call mymac;ec three$';';
__EOT
	#}}}
	cke0 1 0 ./t1 '512117110 140'

	#{{{
	<< '__EOT' ${cat} > ./txitquit.in
define l3 {
	ec l3>; eval "$fun"; ec l3<
}
define l2 {
	ec l2>; eval "$call" l3; ec l2<
}
define l1 {
	ec l1>; eval "$xcall" l2; ec l1<
}
call l1
__EOT
	#}}}
	< ./txitquit.in ${MAILX} ${ARGS} -Sfun=quit -Scall=call -Sxcall=call > ./txitquit-1 2>${E0}
	cke0 xitquit-1 0 ./txitquit-1 '1755936229 12'
	< ./txitquit.in ${MAILX} ${ARGS} -Sfun=quit -Scall=xcall -Sxcall=call > ./txitquit-2 2>${E0}
	cke0 xitquit-2 0 ./txitquit-2 '1755936229 12'
	< ./txitquit.in ${MAILX} ${ARGS} -Sfun=quit -Scall=xcall -Sxcall=xcall > ./txitquit-3 2>${E0}
	cke0 xitquit-3 0 ./txitquit-3 '1755936229 12'
	< ./txitquit.in ${MAILX} ${ARGS} -Sfun=exit -Scall=call -Sxcall=call > ./txitquit-4 2>${E0}
	cke0 xitquit-4 0 ./txitquit-4 '1755936229 12'
	< ./txitquit.in ${MAILX} ${ARGS} -Sfun=exit -Scall=xcall -Sxcall=call > ./txitquit-5 2>${E0}
	cke0 xitquit-5 0 ./txitquit-5 '1755936229 12'
	< ./txitquit.in ${MAILX} ${ARGS} -Sfun=exit -Scall=xcall -Sxcall=xcall > ./txitquit-6 2>${E0}
	cke0 xitquit-6 0 ./txitquit-6 '1755936229 12'

	t_epilog "${@}"
} #}}}

t_wysh() { #{{{
	t_prolog "${@}"

	#{{{
	${cat} <<- '__EOT' > ./t.rc
commandali e \\echo
#
e $ 
e $
e $ i
e "$"
e "$ "
e "$ i"
e ,1"$*"$* $*,
#
e abcd
e a'b'c'd'
e a"b"c"d"
e a$'b'c$'d'
e 'abcd'
e "abcd"
e $'abcd'
e a\ b\ c\ d
e a 'b c' d
e a "b c" d
e a $'b c' d
#
e 'a$`"\'
e "a\$\`'\"\\"
e $'a\$`\'\"\\'
e $'a\$`\'"\\'
# DIET=CURD TIED=
e 'a${DIET}b${TIED}c\${DIET}d\${TIED}e' # COMMENT
e "a${DIET}b${TIED}c\${DIET}d\${TIED}e"
e $'a${DIET}b${TIED}c\${DIET}d\${TIED}e'
#
e a$'\101\0101\x41\u0041\u41\U00000041\U41'c
e a$'\u0041\u41\u0C1\U00000041\U41'c
e a$'\377'c
e a$'\0377'c
e a$'\400'c
e a$'\0400'c
e a$'\U1100001'c
#
e a$'b\0c'd
e a$'b\00c'de
e a$'b\000c'df
e a$'b\0000c'dg
e a$'b\x0c'dh
e a$'b\x00c'di
e a$'b\u0'dj
e a$'b\u00'dk
e a$'b\u000'dl
e a$'b\u0000'dm
e a$'b\U0'dn
e a$'b\U00'do
e a$'b\U000'dp
e a$'b\U0000'dq
e a$'b\U00000'dr
e a$'b\U000000'ds
e a$'b\U0000000'dt
e a$'b\U00000000'du
#
e a$'\cI'b
e a$'\011'b
e a$'\x9'b
e a$'\u9'b
e a$'\U9'b
e a$'\c\'b
e a$'\c\\'b
e a$'b\c\c'd
e a$'b\c\\c'd
e a$'\c@'b c d
	__EOT
	#}}}

	if [ -z "${UTF8_LOCALE}" ]; then
		t_echoskip '[!unicode:no UTF-8 locale]'
	else
		< ./t.rc DIET=CURD TIED= \
		LC_ALL=${UTF8_LOCALE} ${MAILX} ${ARGS} > ./tunicode 2>${EX}
		ck unicode 0 ./tunicode '2886138892 359' '1444508169 628'
	fi

	< ./t.rc DIET=CURD TIED= ${MAILX} ${ARGS} > ./tc 2>${EX}
	ck c 0 ./tc '262869076 363' '1444508169 628'

	<<- '__EOT' ${MAILX} ${ARGS} > ./t3 2>${E0}
	set mager='\hey\'
	varshow mager
	set mager="\hey\\"
	varshow mager
	set mager=$'\hey\\'
	varshow mager
	__EOT
	cke0 3 0 ./t3 '380053216 54'

	# $(())-good {{{
	${cat} << '__EOT' > ./tarith-good.in
# make this work with (ba)sh \
command -v shopt && shopt -s expand_aliases;\
alias p=printf;alias e=echo;alias s=export
s I=10 J=33
e '= BASE'
e "<$(())>"
e "<$((	 ))>"
e "<$((1))>"
e "<$((0))>"
e "<$((0x0))>"
e "<$((0X0))>"
e "<$((000))>"
e "<$((000000000000001))>"
e "<$((2#00000000000000000000000000000000000001))>"
e "<$((0X00000000000000000000000000000000000000000001))>"
e "<$((999999999999999999999999999999999999999999999))>"
e "<$((	10	 ))>"
e "<$((9191919191919))>"
e "<$((0xD))>"
e "<$((013))>"
e "<$((32#VV))>"
e "<$((36#ZZ))>"
e "<$((36#zz))>"
e "<$((	64#zzZZ	))>"
e "<$((64#ZZzz))>"
e "<$((I))>"
e "<$((J))>"
e "<$(( I ))>"
e "<$((	 J		 ))>"
e "<$(( (1) ))>"
e "<$((((1))))>"
e "<$(((((1)))))>"
e "<$(( (J) ))>"
e "<$((((J))))>"
e "<$(((((J)))))>"
e "<$((	(	(	(	J	 )	 )	 )	 ))>"
e '= UNA PLUS/MINUS'
e "<$((+0))>"
e "<$((	  +  0 ))>"
e "<$(( +1))>"
e "<$((+ 1 ))>"
e "<$(( + 4221 ))>"
e "<$(( +0x4221 ))>"
e "<$(( + 64#ZZzz ))>"
e "<$(( +64#ZZzz ))>"
e "<$((+ (1) ))>"
e "<$((+((1))))>"
e "<$((+(((1)))))>"
e "<$((-0))>"
e "<$((	  -  0 ))>"
e "<$(( -1))>"
e "<$((- 1 ))>"
e "<$(( - 4221 ))>"
e "<$(( -0x4221 ))>"
e "<$(( - 64#ZZzz ))>"
e "<$(( -64#ZZzz ))>"
e "<$((- (1) ))>"
e "<$((-((1))))>"
e "<$((-(((1)))))>"
e "<$((+ -(1) ))>"
e "<$((+(-(-1))))>"
e "<$((+(-(-(-1)))))>"
e '= UNA !'
e "<$((!0))>"
e "<$((! 00000000))>"
e "<$((!1))>"
e "<$((! 0x00001))>"
e "<$((! - 0))>"
e "<$((!-1))>"
e '= UNA ~'
e "<$((~0))>"
e "<$((~ 00000000))>"
e "<$((~1))>"
e "<$((~ 0x00001))>"
e "<$((~ 64#zz))>"
e "<$((~-1))>"
e "<$((~ - 1))>"
e "<$((~-0))>"
e "<$((~ - 0))>"
e "<$((~(-0)))>"
e "<$((~((- 0))))>"
e '= BIN +'
e "<$((0+0))>"
e "<$(( 0 + 0 ))>"
e "<$((0+1))>"
e "<$(( 0 + 1 ))>"
e "<$((1+0))>"
e "<$(( 1 + 0 ))>"
e "<$((1+1))>"
e "<$(( 1 + 1 ))>"
e "<$(( (1 + 1) ))>"
e "<$(((((((-1)))) + (((-1))))))>"
e "<$((1111+2222))>"
e "<$((2222+1111))>"
e "<$(( +0x10 + +0x11 ))>"
e "<$(( -0x10 + -0x11 ))>"
e "<$(( -0x10 + -0x11 ))>"
e "<$(( +64#10 + -64#11 ))>"
e "<$(( +0x11 + +0x10 ))>"
e "<$(( -0x11 + -0x10 ))>"
e "<$(( -0x11 + -0x10 ))>"
e "<$(( +64#11 + -64#10 ))>"
e "<$((0x8000000000000000+-1))>"
e "<$((0x8000000000000000+1))>"
e "<$((0x7FFFFFFFFFFFFFFF+-1))>"
e "<$((0x7FFFFFFFFFFFFFFF+1))>"
e "<$((0xFFFFFFFFFFFFFFFF+-1))>"
e "<$((0xFFFFFFFFFFFFFFFF+1))>"
e "<$((0x8000000000000000+-11))>"
e "<$((0x8000000000000000+11))>"
e "<$((0x7FFFFFFFFFFFFFFF+-11))>"
e "<$((0x7FFFFFFFFFFFFFFF+11))>"
e "<$((0xFFFFFFFFFFFFFFFF+-11))>"
e "<$((0xFFFFFFFFFFFFFFFF+11))>"
e '= BIN -'
e "<$((0-0))>"
e "<$(( 0 - 0 ))>"
e "<$((0-1))>"
e "<$(( 0 - 1 ))>"
e "<$((1-0))>"
e "<$(( 1 - 0 ))>"
e "<$((1-1))>"
e "<$(( 1 - 1 ))>"
e "<$(( (1 - 1) ))>"
e "<$(((((((+1)))) - (((+1))))))>"
e "<$((1111-2222))>"
e "<$((2222-1111))>"
e "<$(( +0x10 - +0x11 ))>"
e "<$(( -0x10 - -0x11 ))>"
e "<$(( -0x10 - -0x11 ))>"
e "<$(( +64#10 - -64#11 ))>"
e "<$(( +0x11 - +0x10 ))>"
e "<$(( -0x11 - -0x10 ))>"
e "<$(( -0x11 - -0x10 ))>"
e "<$(( +64#11 - -64#10 ))>"
e "<$((0x8000000000000000--1))>"
e "<$((0x8000000000000000-1))>"
e "<$((0x7FFFFFFFFFFFFFFF--1))>"
e "<$((0x7FFFFFFFFFFFFFFF-1))>"
e "<$((0xFFFFFFFFFFFFFFFF--1))>"
e "<$((0xFFFFFFFFFFFFFFFF-1))>"
e "<$((0x8000000000000000--11))>"
e "<$((0x8000000000000000-11))>"
e "<$((0x7FFFFFFFFFFFFFFF--11))>"
e "<$((0x7FFFFFFFFFFFFFFF-11))>"
e "<$((0xFFFFFFFFFFFFFFFF--11))>"
e "<$((0xFFFFFFFFFFFFFFFF-11))>"
e '= BIN *'
e "<$((0*0))>"
e "<$(( 0 * 0 ))>"
e "<$((0*1))>"
e "<$(( 0 * 1 ))>"
e "<$((1*0))>"
e "<$(( 1 * 0 ))>"
e "<$((1*1))>"
e "<$(( 1 * 1 ))>"
e "<$((1111*2222))>"
e "<$((2222*1111))>"
e "<$(( +0x10 * +0x11 ))>"
e "<$(( -0x10 * -0x11 ))>"
e "<$(( -0x10 * -0x11 ))>"
e "<$(( +64#10 * -64#11 ))>"
e "<$(( +0x11 * +0x10 ))>"
e "<$(( -0x11 * -0x10 ))>"
e "<$(( -0x11 * -0x10 ))>"
e "<$(( +64#11 * -64#10 ))>"
e "<$((0x8000000000000000*-1))>"
e "<$((0x8000000000000000*1))>"
e "<$((0x7FFFFFFFFFFFFFFF*-1))>"
e "<$((0x7FFFFFFFFFFFFFFF*1))>"
e "<$((0xFFFFFFFFFFFFFFFF*-1))>"
e "<$((0xFFFFFFFFFFFFFFFF*1))>"
e "<$((0x8000000000000000*-11))>"
e "<$((0x8000000000000000*11))>"
e "<$((0x7FFFFFFFFFFFFFFF*-11))>"
e "<$((0x7FFFFFFFFFFFFFFF*11))>"
e "<$((0xFFFFFFFFFFFFFFFF*-11))>"
e "<$((0xFFFFFFFFFFFFFFFF*11))>"
e '= BIN /'
e "<$(( 0 / 1 ))>"
e "<$((1/1))>"
e "<$(( 1 / 1 ))>"
e "<$((1111/2222))>"
e "<$((2222/1111))>"
e "<$(( +0x10 / +0x11 ))>"
e "<$(( -0x10 / -0x11 ))>"
e "<$(( -0x10 / -0x11 ))>"
e "<$(( +64#10 / -64#11 ))>"
e "<$(( +0x11 / +0x10 ))>"
e "<$(( -0x11 / -0x10 ))>"
e "<$(( -0x11 / -0x10 ))>"
e "<$(( +64#11 / -64#10 ))>"
e "<$((2/1))>"
e "<$((3/1))>"
e "<$((3/2))>"
e "<$((3/3))>"
e "<$((3/4))>"
e "<$((-1/4))>"
e "<$((0x8000000000000000/-1))>"
e "<$((0x8000000000000000/1))>"
e "<$((0x7FFFFFFFFFFFFFFF/-1))>"
e "<$((0x7FFFFFFFFFFFFFFF/1))>"
e "<$((0xFFFFFFFFFFFFFFFF/-1))>"
e "<$((0xFFFFFFFFFFFFFFFF/1))>"
e "<$((0x8000000000000000/-11))>"
e "<$((0x8000000000000000/11))>"
e "<$((0x7FFFFFFFFFFFFFFF/-11))>"
e "<$((0x7FFFFFFFFFFFFFFF/11))>"
e "<$((0xFFFFFFFFFFFFFFFF/-11))>"
e "<$((0xFFFFFFFFFFFFFFFF/11))>"
e '= BIN %'
e "<$(( 0 % 1 ))>"
e "<$((1%1))>"
e "<$(( 1 % 1 ))>"
e "<$((1111%2222))>"
e "<$((2222%1111))>"
e "<$(( +0x10 % +0x11 ))>"
e "<$(( -0x10 % -0x11 ))>"
e "<$(( -0x10 % -0x11 ))>"
e "<$(( +64#10 % -64#11 ))>"
e "<$(( +0x11 % +0x10 ))>"
e "<$(( -0x11 % -0x10 ))>"
e "<$(( -0x11 % -0x10 ))>"
e "<$(( +64#11 % -64#10 ))>"
e "<$((2%1))>"
e "<$((3%1))>"
e "<$((3%2))>"
e "<$((3%3))>"
e "<$((3%4))>"
e "<$((-1%4))>"
e "<$((0x8000000000000000%-1))>"
e "<$((0x8000000000000000%1))>"
e "<$((0x7FFFFFFFFFFFFFFF%-1))>"
e "<$((0x7FFFFFFFFFFFFFFF%1))>"
e "<$((0xFFFFFFFFFFFFFFFF%-1))>"
e "<$((0xFFFFFFFFFFFFFFFF%1))>"
e "<$((0x8000000000000000%-11))>"
e "<$((0x8000000000000000%11))>"
e "<$((0x7FFFFFFFFFFFFFFF%-11))>"
e "<$((0x7FFFFFFFFFFFFFFF%11))>"
e "<$((0xFFFFFFFFFFFFFFFF%-11))>"
e "<$((0xFFFFFFFFFFFFFFFF%11))>"
e '= BIN <<'
e "<$((0<<0))>"
e "<$(( 0 << 0 ))>"
e "<$((0<<1))>"
e "<$(( 0 << 1 ))>"
e "<$((1<<0))>"
e "<$(( 1 << 0 ))>"
e "<$((1<<1))>"
e "<$(( 1 << 1 ))>"
e "<$((1111<<2222))>"
e "<$((2222<<1111))>"
e "<$(( +0x10 << +0x11 ))>"
e "<$(( -0x10 << -0x11 ))>"
e "<$(( -0x10 << -0x11 ))>"
e "<$(( +64#10 << -64#11 ))>"
e "<$(( +0x11 << +0x10 ))>"
e "<$(( -0x11 << -0x10 ))>"
e "<$(( -0x11 << -0x10 ))>"
e "<$(( +64#11 << -64#10 ))>"
e "<$(( +64 << +1024 ))>"
e "<$((0x8000000000000000<<-1))>"
e "<$((0x8000000000000000<<1))>"
e "<$((0x7FFFFFFFFFFFFFFF<<-1))>"
e "<$((0x7FFFFFFFFFFFFFFF<<1))>"
e "<$((0xFFFFFFFFFFFFFFFF<<-1))>"
e "<$((0xFFFFFFFFFFFFFFFF<<1))>"
e "<$((0x8000000000000000<<-11))>"
e "<$((0x8000000000000000<<11))>"
e "<$((0x7FFFFFFFFFFFFFFF<<-11))>"
e "<$((0x7FFFFFFFFFFFFFFF<<11))>"
e "<$((0xFFFFFFFFFFFFFFFF<<-11))>"
e "<$((0xFFFFFFFFFFFFFFFF<<11))>"
e '= BIN >>'
e "<$((0>>0))>"
e "<$(( 0 >> 0 ))>"
e "<$((0>>1))>"
e "<$(( 0 >> 1 ))>"
e "<$((1>>0))>"
e "<$(( 1 >> 0 ))>"
e "<$((1>>1))>"
e "<$(( 1 >> 1 ))>"
e "<$((1>>>1))>"
e "<$(( 1 >>> 1 ))>"
e "<$((1111>>2222))>"
e "<$((2222>>1111))>"
e "<$((1111>>>2222))>"
e "<$((2222>>>1111))>"
e "<$(( +0x10 >> +0x11 ))>"
e "<$(( -0x10 >> -0x11 ))>"
e "<$(( -0x10 >> -0x11 ))>"
e "<$(( -0x10 >>> -0x11 ))>"
e "<$(( +64#10 >> -64#11 ))>"
e "<$(( +0x11 >> +0x10 ))>"
e "<$(( -0x11 >> -0x10 ))>"
e "<$(( -0x11 >> -0x10 ))>"
e "<$(( +64#11 >> -64#10 ))>"
e "<$(( +64 >> +1024 ))>"
e "<$((0x8000000000000000>>-1))>"
e "<$((0x8000000000000000>>1))>"
e "<$((0x7FFFFFFFFFFFFFFF>>-1))>"
e "<$((0x7FFFFFFFFFFFFFFF>>1))>"
e "<$((0xFFFFFFFFFFFFFFFF>>-1))>"
e "<$((0xFFFFFFFFFFFFFFFF>>1))>"
e "<$((0x8000000000000000>>-11))>"
e "<$((0x8000000000000000>>11))>"
e "<$((0x7FFFFFFFFFFFFFFF>>-11))>"
e "<$((0x7FFFFFFFFFFFFFFF>>11))>"
e "<$((0xFFFFFFFFFFFFFFFF>>-11))>"
e "<$((0xFFFFFFFFFFFFFFFF>>11))>"
e "<$((0xFFFFFFFFFFFFFFFF>>>11))>"
e '= BIN **'
e "<$((0**1))>"
e "<$((2**1))>"
e "<$((2**2))>"
e "<$((2**3))>"
e "<$((2**4))>"
e "<$((10**4))>"
e "<$((10**10))>"
e "<$((10**5+5))>"
e "<$((10**(5+5)))>"
e '= LOG OR'
e "<$((0||0))>"
e "<$(( 000  ||  0X0  ))>"
e "<$((01 || 64#1))>"
e "<$((01 || 64#1))>"
e "<$((0x1234 || 4660))>"
e "<$((0x1234 || 011064))>"
s I=33 J=33;e "<$((I||J))>"
s I=33 J=33;e "<$((	I	  ||	 J   ))>"
e "<$((0||1))>"
e "<$((0||0000000000000000000000001))>"
e "<$((1||2))>"
e "<$((0x1234 || 04660))>"
e "<$((0x1234 || 0x11064))>"
s I=10 J=33;e "<$((I||J))>"
s I=-10 J=-33;e "<$((I||J))>"
s I=-33 J=-33;e "<$((I||J))>"
s I=0 J=-33;e "<$((I||J))>"
s I=33 J=0;e "<$((I||J))>"
e '= LOG AND'
e "<$((0&&0))>"
e "<$(( 000  &&  0X0  ))>"
e "<$((01 && 64#1))>"
e "<$((01 && 64#1))>"
e "<$((0x1234 && 4660))>"
e "<$((0x1234 && 011064))>"
s I=33 J=33;e "<$((I&&J))>"
s I=33 J=33;e "<$((	I	  &&	 J   ))>"
e "<$((0&&1))>"
e "<$((0&&0000000000000000000000001))>"
e "<$((1&&2))>"
e "<$((0x1234 && 04660))>"
e "<$((0x1234 && 0x11064))>"
s I=10 J=33;e "<$((I&&J))>"
s I=-10 J=-33;e "<$((I&&J))>"
s I=-33 J=-33;e "<$((I&&J))>"
s I=0 J=-33;e "<$((I&&J))>"
s I=33 J=0;e "<$((I&&J))>"
e '= BIN BIT_OR'
e "<$((0|0))>"
e "<$(( 0 | 0 ))>"
e "<$((0|1))>"
e "<$(( 0 | 1 ))>"
e "<$((1|0))>"
e "<$(( 1 | 0 ))>"
e "<$((1|1))>"
e "<$(( 1 | 1 ))>"
e "<$((1111|2222))>"
e "<$((2222|1111))>"
e "<$(( +0x10 | +0x11 ))>"
e "<$(( -0x10 | -0x11 ))>"
e "<$(( -0x10 | -0x11 ))>"
e "<$(( +64#10 | -64#11 ))>"
e "<$(( +0x11 | +0x10 ))>"
e "<$(( -0x11 | -0x10 ))>"
e "<$(( -0x11 | -0x10 ))>"
e "<$(( +64#11 | -64#10 ))>"
e "<$(( +64 | +1024 ))>"
e "<$((0x8000000000000000|-1))>"
e "<$((0x8000000000000000|1))>"
e "<$((0x7FFFFFFFFFFFFFFF|-1))>"
e "<$((0x7FFFFFFFFFFFFFFF|1))>"
e "<$((0xFFFFFFFFFFFFFFFF|-1))>"
e "<$((0xFFFFFFFFFFFFFFFF|1))>"
e "<$((0x8000000000000000|-11))>"
e "<$((0x8000000000000000|11))>"
e "<$((0x7FFFFFFFFFFFFFFF|-11))>"
e "<$((0x7FFFFFFFFFFFFFFF|11))>"
e "<$((0xFFFFFFFFFFFFFFFF|-11))>"
e "<$((0xFFFFFFFFFFFFFFFF|11))>"
e '= BIN BIT_XOR'
e "<$((0^0))>"
e "<$(( 0 ^ 0 ))>"
e "<$((0^1))>"
e "<$(( 0 ^ 1 ))>"
e "<$((1^0))>"
e "<$(( 1 ^ 0 ))>"
e "<$((1^1))>"
e "<$(( 1 ^ 1 ))>"
e "<$((1111^2222))>"
e "<$((2222^1111))>"
e "<$(( +0x10 ^ +0x11 ))>"
e "<$(( -0x10 ^ -0x11 ))>"
e "<$(( -0x10 ^ -0x11 ))>"
e "<$(( +64#10 ^ -64#11 ))>"
e "<$(( +0x11 ^ +0x10 ))>"
e "<$(( -0x11 ^ -0x10 ))>"
e "<$(( -0x11 ^ -0x10 ))>"
e "<$(( +64#11 ^ -64#10 ))>"
e "<$(( +64 ^ +1024 ))>"
e "<$((0x8000000000000000^-1))>"
e "<$((0x8000000000000000^1))>"
e "<$((0x7FFFFFFFFFFFFFFF^-1))>"
e "<$((0x7FFFFFFFFFFFFFFF^1))>"
e "<$((0xFFFFFFFFFFFFFFFF^-1))>"
e "<$((0xFFFFFFFFFFFFFFFF^1))>"
e "<$((0x8000000000000000^-11))>"
e "<$((0x8000000000000000^11))>"
e "<$((0x7FFFFFFFFFFFFFFF^-11))>"
e "<$((0x7FFFFFFFFFFFFFFF^11))>"
e "<$((0xFFFFFFFFFFFFFFFF^-11))>"
e "<$((0xFFFFFFFFFFFFFFFF^11))>"
e '= BIN BIT_AND'
e "<$((0&0))>"
e "<$(( 0 & 0 ))>"
e "<$((0&1))>"
e "<$(( 0 & 1 ))>"
e "<$((1&0))>"
e "<$(( 1 & 0 ))>"
e "<$((1&1))>"
e "<$(( 1 & 1 ))>"
e "<$((1111&2222))>"
e "<$((2222&1111))>"
e "<$(( +0x10 & +0x11 ))>"
e "<$(( -0x10 & -0x11 ))>"
e "<$(( -0x10 & -0x11 ))>"
e "<$(( +64#10 & -64#11 ))>"
e "<$(( +0x11 & +0x10 ))>"
e "<$(( -0x11 & -0x10 ))>"
e "<$(( -0x11 & -0x10 ))>"
e "<$(( +64#11 & -64#10 ))>"
e "<$(( +64 & +1024 ))>"
e "<$((0x8000000000000000&-1))>"
e "<$((0x8000000000000000&1))>"
e "<$((0x7FFFFFFFFFFFFFFF&-1))>"
e "<$((0x7FFFFFFFFFFFFFFF&1))>"
e "<$((0xFFFFFFFFFFFFFFFF&-1))>"
e "<$((0xFFFFFFFFFFFFFFFF&1))>"
e "<$((0x8000000000000000&-11))>"
e "<$((0x8000000000000000&11))>"
e "<$((0x7FFFFFFFFFFFFFFF&-11))>"
e "<$((0x7FFFFFFFFFFFFFFF&11))>"
e "<$((0xFFFFFFFFFFFFFFFF&-11))>"
e "<$((0xFFFFFFFFFFFFFFFF&11))>"
e '= BIN EQ'
e "<$((0==0))>"
e "<$(( 000  ==  0X0  ))>"
e "<$((01 == 64#1))>"
e "<$((01 == 64#1))>"
e "<$((0x1234 == 4660))>"
e "<$((0x1234 == 011064))>"
s I=33 J=33;e "<$((I==J))>"
s I=33 J=33;e "<$((	I	  ==	 J   ))>"
e "<$((0==1))>"
e "<$((0==0000000000000000000000001))>"
e "<$((1==2))>"
e "<$((0x1234 == 04660))>"
e "<$((0x1234 == 0x11064))>"
s I=10 J=33;e "<$((I==J))>"
s I=-10 J=-33;e "<$((I==J))>"
s I=-33 J=-33;e "<$((I==J))>"
e '= BIN NE'
e "<$((0!=0))>"
e "<$(( 000  !=  0X0  ))>"
e "<$((01 != 64#1))>"
e "<$((01 != 64#1))>"
e "<$((0x1234 != 4660))>"
e "<$((0x1234 != 011064))>"
s I=33 J=33;e "<$((I!=J))>"
s I=33 J=33;e "<$((	I	  !=	 J   ))>"
e "<$((0!=1))>"
e "<$((0!=0000000000000000000000001))>"
e "<$((1!=2))>"
e "<$((0x1234 != 04660))>"
e "<$((0x1234 != 0x11064))>"
s I=10 J=33;e "<$((I!=J))>"
s I=-10 J=-33;e "<$((I!=J))>"
s I=-33 J=-33;e "<$((I!=J))>"
e '= BIN LE'
e "<$((0<=0))>"
e "<$(( 000  <=  0X0  ))>"
e "<$((01 <= 64#1))>"
e "<$((01 <= 64#2))>"
e "<$((02 <= 64#1))>"
e "<$((0x1234 <= 4660))>"
e "<$((0x1234 <= 011064))>"
e "<$((0x1233 <= 011064))>"
e "<$((0x1235 <= 011064))>"
s I=33 J=33;e "<$((I<=J))>"
s I=33 J=33;e "<$((I<=J))>"
s I=32 J=33;e "<$((I<=J))>"
s I=34 J=33;e "<$((I<=J))>"
s I=-33 J=-33;e "<$((I<=J))>"
s I=-33 J=-33;e "<$((I<=J))>"
s I=-32 J=-33;e "<$((I<=J))>"
s I=-34 J=-33;e "<$((I<=J))>"
e '= BIN GE'
e "<$((0>=0))>"
e "<$(( 000  >=  0X0  ))>"
e "<$((01 >= 64#1))>"
e "<$((01 >= 64#2))>"
e "<$((02 >= 64#1))>"
e "<$((0x1234 >= 4660))>"
e "<$((0x1234 >= 011064))>"
e "<$((0x1233 >= 011064))>"
e "<$((0x1235 >= 011064))>"
s I=33 J=33;e "<$((I>=J))>"
s I=33 J=33;e "<$((I>=J))>"
s I=32 J=33;e "<$((I>=J))>"
s I=34 J=33;e "<$((I>=J))>"
s I=-33 J=-33;e "<$((I>=J))>"
s I=-33 J=-33;e "<$((I>=J))>"
s I=-32 J=-33;e "<$((I>=J))>"
s I=-34 J=-33;e "<$((I>=J))>"
e '= BIN LT'
e "<$((0<0))>"
e "<$(( 000  <  0X0	))>"
e "<$((01 < 64#1))>"
e "<$((01 < 64#2))>"
e "<$((02 < 64#1))>"
e "<$((0x1234 < 4660))>"
e "<$((0x1234 < 011064))>"
e "<$((0x1233 < 011064))>"
e "<$((0x1235 < 011064))>"
s I=33 J=33;e "<$((I<J))>"
s I=33 J=33;e "<$((I<J))>"
s I=32 J=33;e "<$((I<J))>"
s I=34 J=33;e "<$((I<J))>"
s I=-33 J=-33;e "<$((I<J))>"
s I=-33 J=-33;e "<$((I<J))>"
s I=-32 J=-33;e "<$((I<J))>"
s I=-34 J=-33;e "<$((I<J))>"
e '= BIN GT'
e "<$((0>0))>"
e "<$(( 000  >  0X0	))>"
e "<$((01 > 64#1))>"
e "<$((01 > 64#2))>"
e "<$((02 > 64#1))>"
e "<$((0x1234 > 4660))>"
e "<$((0x1234 > 011064))>"
e "<$((0x1233 > 011064))>"
e "<$((0x1235 > 011064))>"
s I=33 J=33;e "<$((I>J))>"
s I=33 J=33;e "<$((I>J))>"
s I=32 J=33;e "<$((I>J))>"
s I=34 J=33;e "<$((I>J))>"
s I=-33 J=-33;e "<$((I>J))>"
s I=-33 J=-33;e "<$((I>J))>"
s I=-32 J=-33;e "<$((I>J))>"
s I=-34 J=-33;e "<$((I>J))>"
#
# COMMA below
e '= PRECEDENCE I'
e "<$(( 1 + 2 + 3 ))>"
e "<$(( 1 - 2 + 3 ))>"
e "<$(( 3 - 2 - 1 ))>"
e "<$(( 3 - 2 + 1 ))>"
e "<$(( - 2 + 1 ))>"
e "<$(( 2 + -1 ))>"
e "<$(( ! 2 + 1 ))>"
e "<$(( 2 + !1 ))>"
e "<$(( 3 * 2 + 2 ))>"
e "<$(( 3 + 2 * 2 ))>"
e "<$(( 3 * 2 * 2 ))>"
e "<$(( 9 / 3 + 2 ))>"
e "<$(( 9 + 3 / 2 ))>"
e "<$(( 9 / 3 / 2 ))>"
e "<$(( 9 << 1 + 2 ))>"
e "<$(( 9 + 3 << 2 ))>"
e "<$(( 9 << 3 << 2 ))>"
e "<$(( 9 >> 1 + 2 ))>"
e "<$(( 9 + 3 >> 2 ))>"
e "<$(( 19 >> 3 >> 1 ))>"
e "<$(( 19 >> 3 << 1 ))>"
e "<$(( 19 << 3 >> 1 ))>"
e "<$(( 2 + 3 < 3 * 2 ))>"
e "<$(( 2 << 3 >= 3 << 2 ))>"
e "<$(( 0xfD & 0xF == 0xF ))>"
e "<$((0xfD&0xF==0xF))>"
e "<$(( 3 * 7 , 2 << 8 ,  9 - 7 ))>"
e "<$((3*7,2<<8,9-7))>"
e '= PARENS'
e "<$(((1 + 2) + 3))>"
e "<$(((1+2)+3))>"
e "<$((1 - (2 + 3)))>"
e "<$((1-(2+3)))>"
e "<$((3 - (2 - 1)))>"
e "<$((3-(2-1)))>"
e "<$((3 - ( 2 + 1 )))>"
e "<$((3-(2+1)))>"
e "<$((- (2 + 1)))>"
e "<$((-(2+1)))>"
e "<$((! (2 + 1)))>"
e "<$((!(2+1)))>"
e "<$((3 * (2 + 2)))>"
e "<$((3*(2+2)))>"
e "<$(((3 + 2) * 2))>"
e "<$(((3+2)*2))>"
e "<$((3 * (2 * 2)))>"
e "<$((3*(2*8)))>"
e "<$((9 / (3 + 2)))>"
e "<$((9/(3+2)))>"
e "<$((( 9 + 3 ) / 2))>"
e "<$(((9+3)/2))>"
e "<$((9 / ( 3 / 2 )))>"
e "<$((9/(3/2)))>"
e "<$((( 9 << 1 ) + 2))>"
e "<$(((9<<1)+2))>"
e "<$((9 + (3 << 2)))>"
e "<$((9+(3<<2)))>"
e "<$((9 << (3 << 2)))>"
e "<$((9<<(3<<2)))>"
e "<$(((9 >> 1) + 2))>"
e "<$(((9>>1)+2))>"
e "<$((9 + (3 >> 2)))>"
e "<$((9+(3>>2)))>"
e "<$((19 >> (3 >> 1)))>"
e "<$((19>>(3>>1)))>"
e "<$((19 >> (3 << 1)))>"
e "<$((19>>(3<<1)))>"
e "<$((19 << (3 >> 1)))>"
e "<$((19<<(3>>1)))>"
e "<$((2 + (3 < 3) * 2))>"
e "<$((2+(3<3)*2))>"
e "<$((2 << ((3 >= 3) << 2)))>"
e "<$((2<<((3>=3)<<2)))>"
e "<$(((0xfD & 0xF) == 0xF))>"
e "<$(((0xfD&0xF)==0xF))>"
e "<$((3 * (7 , 2) << (8 ,  9 - 7)))>"
e "<$((3*(7,2)<<(8,9-7)))>"
#
# COND BELOW
e '= ASSIGN I'
unset I;p "<$(( I = 3 ))>";e "<$I>"
unset I;p "<$((I=3))>";e "<$I>"
s I=10;p "<$((I=3))>";e "<$I>"
s I=10;p "<$((I+=1))>";e "<$I>"
s I=10;p "<$((I-=1))>";e "<$I>"
s I=10;p "<$((I*=1))>";e "<$I>"
s I=10;p "<$((I*=2))>";e "<$I>"
s I=10;p "<$((I/=1))>";e "<$I>"
s I=10;p "<$((I/=2))>";e "<$I>"
s I=10;p "<$((I%=1))>";e "<$I>"
s I=10;p "<$((I%=2))>";e "<$I>"
s I=10;p "<$((I**=1))>";e "<$I>"
s I=10;p "<$((I**=2))>";e "<$I>"
s I=10;p "<$((I**=1+1))>";e "<$I>"
s I=10;p "<$((I|=1))>";e "<$I>"
s I=10;p "<$((I^=1))>";e "<$I>";p "<$((I^=1))>";e "<$I>"
s I=10;p "<$((I&=2))>";e "<$I>"
s I=10;p "<$((I>>=1))>";e "<$I>"
s I=10;p "<$((I<<=1))>";e "<$I>"
s I=-1;p "<$((I>>>=1))>";e "<$I>"
e '= ASSIGN II'
s I=2;p "<$(((I+=1)-1))>";e "<$I>"
s I=4;p "<$(((I-=1)+1))>";e "<$I>"
s I=0 J=0;p "<$(((I=5)*(J=7)+1))>";e "<$I><$J>"
s I=99 J=17;p "<$(((I+=1)*(J-=2)+1))>";e "<$I><$J>"
s I=10;p "<$((I=2,I|=1))>";e "<$I>"
s I=0 J=0 Y=0 Z=0;p "<$((I=1,J=2,Y=3,Z=4,Z+=I+J+Y))>";e "<$I><$J><$Y><$Z>"
e '= POSTFIX'
s I=1;p "<$((I++))>";e "<$I>"
s I=1 J=0;p "<$((J=I++))>";e "<$I><$J>"
s I=1 J=10;p "<$((J++*I++))>";e "<$I><$J>"
s I=1 J=10;p "<$(((J++)*(I++)))>";e "<$I><$J>"
s I=1;p "<$((I--))>";e "<$I>"
s I=1 J=0;p "<$((J=I--))>";e "<$I><$J>"
s I=1 J=10;p "<$((J--*I--))>";e "<$I><$J>"
s I=1 J=10;p "<$(((J--)*(I--)))>";e "<$I><$J>"
e '= PREFIX'
s I=1;p "<$((++I))>";e "<$I>"
s I=1 J=0;p "<$((J=++I))>";e "<$I><$J>"
s I=1 J=10;p "<$((++J*++I))>";e "<$I><$J>"
s I=1 J=10;p "<$((++(J)*++(I)))>";e "<$I><$J>"
s I=1 J=10;p "<$(((++J)*(++I)))>";e "<$I><$J>"
s I=1;p "<$((--I))>";e "<$I>"
s I=1 J=0;p "<$((J=--I))>";e "<$I><$J>"
s I=2 J=10;p "<$((--J*--I))>";e "<$I><$J>"
s I=1 J=10;p "<$((--(J)*--(I)))>";e "<$I><$J>"
s I=1 J=10;p "<$(((--J)*(--I)))>";e "<$I><$J>"
e '= VAR RECUR'
s I='1 + 1';p "<$((I))>";e "<$I>"
s I='1 + 1';p "<$((+I))>";e "<$I>"
s I='1 + 1';p "<$((++I))>";e "<$I>"
s I='1 + 1';p "<$((I++))>";e "<$I>"
s I='1 + 1';p "<$((1+I))>";e "<$I>"
s I='1 + 1 * 2';p "<$((I+1))>";e "<$I>"
s I='(1 + 1) * 2';p "<$((I+1))>";e "<$I>"
s I='1 + 1' J='3 / 2';p "<$((I=I+J))>";e "<$I><$J>"
s I='1 + 1';p "<$((I=I))>";e "<$I>"
s I='1 + 1';p "<$((I=+I))>";e "<$I>"
s I='1 + 1';p "<$((I=1+I))>";e "<$I>"
s I='1 + 1 * 2';p "<$((I=I+1))>";e "<$I>"
s I='(1 + 1) * 2';p "<$((I=I+1))>";e "<$I>"
s I='1 + 1' J='3 / 2';p "<$((I+=I+J))>";e "<$I><$J>"
e '= COMMA'
e "<$(( 1 , 2 ))>"
e "<$(( 1 , 2 , 3 ))>"
e "<$(( 1 , 2	,	3 , 4 ))>"
e "<$((1,2,3,4))>"
s I='1 + 1';p "<$(( I=10 , I+=I, I=I**2, I/=3 ))>";e "<$I>"
s I1=I2=10 I2=3;p "<$((I1,I2))>";e "<$I1><$I2>"
e '= COND'
e "<$(( +0 ? 2 : 3 ))>"
e "<$((-0?2:3))>"
e "<$(( +1 ? 2 : 3 ))>"
e "<$(( 1-1 ? 2 : 3 ))>"
e "<$(( 1-0 ? 2 : 3 ))>"
e "<$((-1?2:3))>"
e "<$(( 0x1234 ? 111 : 222 ))>"
e "<$((1**2 ? 5 : 7))>"
e "<$((0**2 ? 5 : 7))>"
e "<$((0**2>=0?5:7))>"
e "<$((-1<=0**2?5:7))>"
e "<$((1<=0**2?5:7))>"
e "<$((1>2||1*0?5:7))>"
e "<$((1>2&&1*0?5:7))>"
e "<$((1<2&&1*0?5:7))>"
e "<$((1<2&&1*0+1?5:7))>"
e '-- COND .2'
e "<$(( 1 < 2 ? -1 : 1 > 2 ? 1 : 0 ))>"
e "<$((1 < 1 ? -1 : 1 > 1 ? 1 : 0))>"
e "<$((2<1?-1:2>1?1:0))>"
e "<$((4<5 ? 1 : 32))>"
e "<$((4>5 ? 1 : 32))>"
e "<$((4>(2+3) ? 1 : 32))>"
e "<$((4<(2+3) ? 1 : 32))>"
e "<$(((2+2)<(2+3) ? 1 : 32))>"
e "<$(((2+2)>(2+3) ? 1 : 32))>"
## grouping protects precedence in : parts (syntax error tests below)
e '-- COND .3'
e "<$((1-1 < 1 ? 2,4 : 1,3))>"
e "<$((0<1?2,4:(1,3)))>"
e "<$((0,1,2,0?2,4:1,3))>"
e "<$((0,1,2,1?2,4:1,3))>"
e "<$((0,1,2,0?2,4:(1,3)))>"
e "<$((0,1,2,1?2,4:(1,3)))>"
e "<$((0,1,2,0?(2,4):1,3))>"
e "<$((0,1,2,1?(2,4):1,3))>"
e "<$((0,1,2,0?(2,4):(1,3)))>"
e "<$((0,1,2,1?(2,4):(1,3)))>"
e "<$((0?2:((0,3)?1:4)))>"
e "<$((1?2:3,0?1:4))>"
e "<$((1?2:3,0?1:4?5:6))>"
e "<$((1?2:(3,0)?1:4?5:6))>"
e "<$((1?2:3,0?4,5:5,6?7,8:9,10))>"
e "<$((1?2:(3,0)?4,5:5,6?7,8:9,10))>"
e "<$((1?2:(3,0)?(4,5):5,6?7,8:9,10))>"
e "<$((1?2:(3,0)?(4,5):(5,6)?7,8:9,10))>"
e "<$((1?2:(3,0)?(4,5):(5,6)?(7,8):9,10))>"
e "<$((1?2:(3,0)?(4,5):(5,6)?(7,8):(9,10)))>"
e "<$((1?2:3,1?4,5:5,6?7,8:9,10))>"
e "<$((1?2:(3,1)?4,5:5,6?7,8:9,10))>"
e "<$((1?2:(3,1)?(4,5):5,6?7,8:9,10))>"
e "<$((1?2:(3,1)?(4,5):(5,6)?7,8:9,10))>"
e "<$((1?2:(3,1)?(4,5):(5,6)?(7,8):9,10))>"
e "<$((1?2:(3,1)?(4,5):(5,6)?(7,8):(9,10)))>"
e "<$((0?2:(3,1)?(4,5):(5,6)?(7,8):(9,10)))>"
e "<$((0?2:(3,1)?4,5:(5,6)?7,8:(9,10)))>"
e "<$((0?2:(3,0)?(4,5):(5,6)?(7,8):(9,10)))>"
e "<$((0?2:(3,0)?4,5:(5,6)?7,8:(9,10)))>"
e "<$((0?2:(3,0)?(4,5):(5,0)?(7,8):(9,10)))>"
e "<$((0?2:(3,0)?4,5:(5,0)?7,8:(9,10)))>"
e "<$((0?2:3,0?4,5:(5,0)?7,8:(9,10)))>"
e "<$((0?2:(3,0)?4,5:5,0?7,8:(9,10)))>"
e "<$((0?2:(3,0)?4,5:(5,0)?7,8:9,10))>"
e '-- COND .4'
e "<$((1?2?3?4?5:6:7:8:9))>"
e "<$((1?2?3?0?5:6:7:8:9))>"
e "<$((1?2?0?0?5:6:7:8:9))>"
e "<$((1?0?0?0?5:6:7:8:9))>"
e "<$((0?0?0?0?5:6:7:8:9))>"
e "<$((0?3+4?10:11:5+6?12:13))>"
e "<$((1?3+4?10:11:5+6?12:13))>"
e "<$((0?(3+4)?(10):(11):((5+6)?12:13)))>"
e "<$((1?(3+4)?(10):(11):((5+6)?12:13)))>"
e '-- COND .5'
e "<$((0?3+4?10:11?20+1:22*1:5+6?12:13))>"
e "<$((1?3+4?10:11?20+1:22*1:5+6?12:13))>"
e "<$((0?(3+4)?(10):(11)?(20+1):(22*1):((5+6)?12:13)))>"
e "<$((1?(3+4)?(10):(11)?(20+1):(22*1):((5+6)?12:13)))>"
e '-- COND .6'
e "<$((0?3+4?9:11?20+1:22*1:5+6?12:13))>"
e "<$((1?3+4?9:11?20+1:22*1:5+6?12:13))>"
e "<$((0?10+11?20+1?22*1?23**1:24**1:25/1?26%27:56>>1:-1:-2))>"
e "<$((1?0?20+1?22*1?23**1:24**1:25/1?26%27:56>>1:-1:-2))>"
e "<$((1?10?20+1?22*1?23**1:24**1:25/1?26%27:56>>1:-1:-2))>"
e "<$((1?10?0?22*1?23**1:24**1:25/1?26%27:56>>1:-1:-2))>"
e "<$((1?10?20?0?23**1:24**1:25/1?26%27:56>>1:-1:-2))>"
e "<$((1?10?20?22*1?0:24**1:25/1?26%27:56>>1:-1:-2))>"
e "<$((1?10?20?22*1?23**1:0:25/1?26%27:56>>1:-1:-2))>"
e "<$((1?10?20?22*1?23**1:24**1:0?26%27:56>>1:-1:-2))>"
e "<$((1?10?20?22*1?23**1:24**1:25/1?0:56>>1:-1:-2))>"
e '-- COND .7'
s I1=2 I2=3 I3=4 I4=5;\
	p "<$(( (I1 < I2) ? (I2 < I3) ? I3 *= I3 : (I2 *= I2) : (I1 *= I1)))>";\
	e "<$I1><$I2><$I3><$I4>"
s I1=2 I2=3 I3=4 I4=5;\
	p "<$(( (I1 < I2) ? ((I2 < I3) ? I3 *= I3 : (I2 *= I2)) : (I1 *= I1)))>";\
	e "<$I1><$I2><$I3><$I4>"
s I1=2 I2=3 I3=4 I4=5;\
	p "<$((((I1<I2)?((I2<I3)?(I3*=I3):(I2*=I2)):(I1*=I1))))>";\
	e "<$I1><$I2><$I3><$I4>"
s I1=2 I2=3 I3=4 I4=5;\
p "<$(((I1<I2)?(I2<I3)?(I3<I4)?I4*=I4:(I3*=I3):(I2*=I2):(I1*=I1)))>";\
	e "<$I1><$I2><$I3><$I4><$I5>"
# only first
s I1=2 I2=3 I3=4 I4=5;\
	p "<$(( (I1 < I2) ? (I2 > I3) ? I3 *= I3 : (I2 *= I2) : (I1 *= I1)))>";\
	e "<$I1><$I2><$I3><$I4>"
s I1=2 I2=3 I3=4 I4=5;\
	p "<$(((I1<I2)?(I2>I3)?I3*=I3:(I2*=I2):(I1*=I1)))>";\
	e "<$I1><$I2><$I3><$I4>"
s I1=2 I2=3 I3=4 I4=5;\
	p "<$(( (I1 < I2) ? ((I2 > I3) ? I3 *= I3 : (I2 *= I2)) : (I1 *= I1)))>";\
	e "<$I1><$I2><$I3><$I4>"
s I1=2 I2=3 I3=4 I4=5;\
	p "<$(( ((I1 < I2) ? ((I2 > I3) ? (I3 *= I3):(I2 *= I2)):(I1 *= I1))))>";\
	e "<$I1><$I2><$I3><$I4>"
s I1=2 I2=3 I3=4 I4=5;\
p "<$(((I1<I2)?(I2>I3)?(I3>I4)?I4*=I4:(I3*=I3):(I2*=I2):(I1*=I1)))>";\
	e "<$I1><$I2><$I3><$I4>"
# last not etc.
s I1=2 I2=3 I3=4 I4=5;\
p "<$(((I1<I2)?(I2<I3)?(I3>I4)?I4*=I4:(I3*=I3):(I2*=I2):(I1*=I1)))>";\
	e "<$I1><$I2><$I3><$I4>"
s I1=2 I2=3 I3=4 I4=5;\
p "<$(((I1<I2)?(I2>I3)?(I3<I4)?I4*=I4:(I3*=I3):(I2*=I2):(I1*=I1)))>";\
	e "<$I1><$I2><$I3><$I4><$I5>"
s I1=2 I2=3 I3=4 I4=5;\
p "<$(((I1>I2)?(I2<I3)?(I3<I4)?I4*=I4:(I3*=I3):(I2*=I2):(I1*=I1)))>";\
	e "<$I1><$I2><$I3><$I4><$I5>"
e '-- COND .8'
s I=0;p "<$((1?I=2:(I=3),8,10))>";e "<$I>"
s I=0;p "<$((1?20:(I+=2)))>";e "<$I>"
s I=0;p "<$((1?I+=10:(I+=2)))>";e "<$I>"
s I=0;p "<$((0?I+=2:20))>";e "<$I>"
s I=0;p "<$((0?I+=2:(I+=10)))>";e "<$I>"
s I=0;p "<$((0?(I+=2):(20)))>";e "<$I>"
s I=0;p "<$((0?(I+=2):(I+=20)))>";e "<$I>"
e '-- COND .9'
s I1=+E+ I2=1+1;p "<$((0?I1:I2))>";e "<$I1><$I2>"
s I1=1+1 I2=+E+;p "<$((1?I1:I2))>";e "<$I1><$I2>"
s I1=+E+ I2=1+1;p "<$((0?I1=1:(I2=2)))>";e "<$I1><$I2>"
s I1=1+1 I2=+E+;p "<$((1?I1=1:(I2=2)))>";e "<$I1><$I2>"
s I1=+E+ I2=1+1;p "<$((0?I1*=I1:(I2*=I2)))>";e "<$I1><$I2>"
s I1=1+1 I2=+E+;p "<$((1?I1*=I1:(I2*=I2)))>";e "<$I1><$I2>"
e '-- COND .10'
s I1=+E+ I2=+E+ I3=+E+ I4=-1;p "<$((0?I1?I2:I3:I4))>";e "<$I1><$I2><$I3><$I4>"
s I1=1 I2=2 I3=+E+ I4=+E+;p "<$((1?I1?I2:I3:I4))>";e "<$I1><$I2><$I3><$I4>"
s I1=0 I2=+E+ I3=3 I4=+E+;p "<$((1?I1?I2:I3:I4))>";e "<$I1><$I2><$I3><$I4>"
e '= WILD I'
e "<$((	3			  +			  (		11			)	))>"
e "<$((1 + (2 - 2)))>"
e "<$((1 + (2 - 2)))>"
e "<$(( (( 3 / 3 )) + ((1*1*1)) - (( 7 % 6 ))))>"
e "<$(( 3+((2 * 2))/6 ))>"
e "<$(( 1 + 1 - 3 * 3 + 99-88 / 17))>"
e "<$(( 1 << 2 % 1+2 * 4 - (2 + 2 + 1) * 6 / 7 + 4 * 2 + (81/9)))>"
s I1=I2=10 I2=3;p "<$((I1 + I2))>";e "<$I1><$I2>"
s I1=I2=10 I2=3;p "<$((I1 * I2))>";e "<$I1><$I2>"
s I1=I2=10 I2=3;p "<$((I1 % I2))>";e "<$I1><$I2>"
e '= WILD II'
s I=10;p "<$((3+(3*(I=11))))>";e "<$I>"
s I=10;p "<$((3+(3*(I++))))>";e "<$I>"
s I=10;p "<$((3+(3*(I=11,I++))))>";e "<$I>"
s I=10;p "<$((3+(3*(I=11,++I))))>";e "<$I>"
s I=10;p "<$((3+(3*(I=11,++++I))))>";e "<$I>"
s I=10;p "<$((3+(3*(I=11,+++++++++++++++++++++++-+++++I))))>";e "<$I>"
e "<$((3+(3*(+++++++++++++++++++++++-+++++10))))>"
s I=10;p "<$(( +10 + + +I ))>";e "<$I>"
s I=10;p "<$(( +10 + ++I ))>";e "<$I>"
s I=10;p "<$(( +10 ++ +I ))>";e "<$I>"
s I=10;p "<$(( +10 +++ I ))>";e "<$I>"
s I=10;p "<$(( +10+++I ))>";e "<$I>"
s I=10;p "<$((+10++I))>";e "<$I>"
s I=10;p "<$((+10 + + + ++++ +I))>";e "<$I>"
e "<$(( +10 + + + ++++ +11 ))>"
e "<$(( +10 + + + ++++ ++11 ))>"
e "<$((+10++++++++11))>"
e "<$((0||0||0||0||0||0||0||0||0||0))>"
e "<$((0||0||0||0||0||0||0||0||0||3||0||0))>"
e "<$((0||0||0||0||0||0||0||0||0||3||0&&0))>"
e "<$((0||0||0||0||0||0||0||0||0||3&&0))>"
e "<$(((0||0||0||0||0||0||0||0||0||3||0)&&0))>"
e "<$(((0||0||0||0||0||0||0||0||0||3||0)&&3))>"
s I1=10 I2=20;p "<$((I1+=I2+=I2))>";e "<$I1><$I2>"
s I1=10 I2=20;p "<$((I1+=I2+=I1))>";e "<$I1><$I2>"
s I1=10 I2=20;p "<$((I1+=I2+=I1+=I2))>";e "<$I1><$I2>"
s I1=10 I2=20;p "<$((I1+=I2+=I1+=I1))>";e "<$I1><$I2>"
e '= WILD RECUR' # (some yet)
s I1=I2=10 I2=5;p "<$((I1+=I2))>";e "<$I1><$I2>"
s I1=I2=10 I2=5 I3=I2+=1;p "<$((I1))>";e "<$I1><$I2><$I3>"
s I1=I2=10 I2=5 I3=I2+=1;p "<$((I1,I3))>";e "<$I1><$I2><$I3>"
s I1=I2=10 I2=5 I3=I2+=1;p "<$((I1+I3))>";e "<$I1><$I2><$I3>"
s I1=I2=10 I2=5 I3=I2+=1;p "<$((I1?I1:I3))>";e "<$I1><$I2><$I3>"
s I1=I2=0 I2=5 I3=I2+=1;p "<$((I1?I1:I3))>";e "<$I1><$I2><$I3>"
s I1=I1=10 I2=5 I3=I2+=1;p "<$((I1=0?I1:I3))>";e "<$I1><$I2><$I3>"
s I1=I1=10 I2=5 I3=I2+=1;p "<$((I1=1?I1:I3))>";e "<$I1><$I2><$I3>"
s I1=I2='(I2=10)+1' I2=5 I3=I2+=1;p "<$((I1,I3))>";e "<$I1><$I2><$I3>"
s I1=I2='(I2=(I2=10)+1)' I2=5 I3=I2+=1;p "<$((I1,I3))>";e "<$I1><$I2><$I3>"
s I1=I2=10 I2=5 I3=I2+=1;p "<$((I1+I3*I1*I3/I1%I3))>";e "<$I1><$I2><$I3>"
s I1=I2=10 I2=5 I3=I2+=1;p "<$((I1+I3*I1*I3/I1%I3))>";e "<$I1><$I2><$I3>"
s I1=I2=+E+ I2=5;p "<$((I1=10))>";e "<$I1><$I2>"
s I1=I2=+E+ I2=5;p "<$((0?I1:++I2))>";e "<$I1><$I2>"
s I1=I2=10 I2=5;p "<$((I2,(1?I1:++I2)))>";e "<$I1><$I2>"
s I1=5 I2=10 I3=20;p "<$((I1-=5,1?I2:I3))>";e "<$I1><$I2><$I3>"
s I1=5 Ix=6 I2=10 I3=20;p "<$((I1=Ix,1?I2:I3))>";e "<$I1><$I2><$I3>"
s I1=5 Ix=6 I2=10 I3=20;p "<$((I1=Ix?I2:I3))>";e "<$I1><$I2><$I3>"
s I1=5 Ix=6 I2=10 I3=20;p "<$((I1*=Ix?I2:I3))>";e "<$I1><$I2><$I3>"
s I1=5 Ix=6 I2=10 I3=20;p "<$((0,I1*=Ix?I2:I3))>";e "<$I1><$I2><$I3>"
s I1=5 Ix=6 I2=10 I3=20;p "<$((I1*=Ix?I2:I3,Ix=21,I1*=Ix?I2:I3))>";e "<$I1><$I2><$I3>"
e "<$((0,1,2,0?(3,4):(((5,0)))?0?0?0?6:7:8:9:10?11?((12?((13?(((0?+14:-14))):0)):0)):0?15:0?16:17?18:0:-19))>"
e '= TEND'
e "<$((0?44/0:99))>"
e "<$((0?4**-1:99))>"
e "<$((0?4**-10:99))>"
e '= T+1 (contractions)'
s I=10 J=33 J-I=11
e "<$((I + ((J - I) / 2)))>"
e "<$((I+(J-I/2)))>"
e "<$((I+(((J)-I)/2)))>"
e "<$((10 + ((33 - 10) / 2)))>"
e "<$((10+((33-10)/2)))>"
p "<$((I=I + ((J - I) / 2)))>"; e "<$I>"
s I=10; p "<$((I=I+(J-I/2)))>"; e "<$I>"
s I=10; p "<$((I=I+(((J)-I)/2)))>"; e "<$I>"
s I=10; p "<$((I=10 + ((33 - 10) / 2)))>"; e "<$I>"
s I=10; p "<$((I=10+((33-10)/2)))>"; e "<$I>"
__EOT
	#}}}
	< ./tarith-good.in ${MAILX} ${ARGS} \
		-Y 'commandalias ca \\commandalias' \
		-Y 'ca p \\echon' -Y 'ca e \\echo' -Y 'ca s \\set' \
		> ./tarith-good 2>${E0}
	cke0 arith-good 0 ./tarith-good '1088183977 6679'

	# $(())-bad {{{
	${cat} <<- '__EOT' > ./tarith-bad.in
# make this work with (ba)sh \
command -v shopt && shopt -s expand_aliases;\
alias p=printf;alias e=echo;alias s=export
# For sh(1) place some "e"s in follow lines
e '= T0'
e "<$((2 2))>"
e "<$((I1=1 I1=2))>"
e "<$((I1 I1))>"
e '= T1'
e "<$((3425#56))>"
e "<$((7=43))>"
e "<$((2#44))>"
e "<$((44/0))>"
e "<$((4**-1))>"
e "<$((4**-10))>"
e '= T2'
e "<$((	 ,   2	 ))>"
e "<$((,2))>"
e "<$((2,))>"
e "<$((1,,2))>"
e '= T3'
e "<$((3+(3*I=11)))>"
e "<$((3+(3*=11)))>"
e "<$((3+(3=11)))>"
e "<$((3+(=11)))>"
e '= T4'
e "<$((?))>"
e "<$((0?))>"
e "<$((?1))>"
e "<$((1?))>"
e "<$((1?2))>"
e "<$((:))>"
e "<$((1:))>"
e "<$((:2))>"
e "<$((1:2))>"
e "<$((0 ? 0 ? 0 : 1 : 2 : 3))>"
e "<$((0 ? 0 ? 0 : 1 :))>"
e "<$((0 ? 0 ? 0 : 1))>"
e '= T5'
s I='1 + 1';p "<$((++I))>"
	e "<$I>"
s I='1 + 1 +';p "<$((I))>"
	e "<$I>"
s I='1 + 1';p "<$((I+))>"
	e "<$I>"
e '= T6'
s I=10;p "<$((++I=3))>"
	e "<$I>"
s I=10;p "<$((--I=3))>"
	e "<$I>"
s I=10;p "<$(((++I)=3))>"
	e "<$I>"
s I=10;p "<$(((--I)=3))>"
	e "<$I>"
s I=1 J=10;p "<$(((J)++*(I)++))>"
	e "<$I><$J>"
s I=1 J=10;p "<$(((J)--*(I)--))>"
	e "<$I><$J>"
e "<$((3+(3*(I=11)++)))>"
e "<$((3+(3*((I=11)++))))>"
e '= T7'
s I1=2 I2=3 I3=4;\
	p "<$((I1<I2?I3*=I3:I2*=I2))>"
	e "0<$I1><$I2><$I3>"
s I1=2 I2=3 I3=4 I4=5;\
	p "<$(((I1<I2)?(I2<I3)?I3*=I3:I2*=I2:I1*=I1))>"
	e "1<$I1><$I2><$I3><$I4>"
s I1=2 I2=3 I3=4 I4=5 I5=6;\
	p "<$(((I1<I2)?(I2>I3)?(I3<I4)?(I4<I5)?I5*=I5:I4*=I4:I3*=I3:I2*=I2:I1*=I1))>"
	e "2<$I1><$I2><$I3><$I4><$I5>"
s I1=2 I2=3 I3=4 I4=5 I5=6;\
	p "<$(((I1<I2)?(I2>I3)?(I3<I4)?(I4<I5)?(I5*=I5):I4*=I4:I3*=I3:I2*=I2:I1*=I1))>"
	e "3<$I1><$I2><$I3><$I4><$I5>"
s I1=2 I2=3 I3=4 I4=5 I5=6;\
	p "<$(((I1<I2)?(I2>I3)?(I3<I4)?(I4<I5)?(I5*=I5):(I4*=I4):I3*=I3:I2*=I2:I1*=I1))>"
	e "4<$I1><$I2><$I3><$I4><$I5>"
s I1=2 I2=3 I3=4 I4=5 I5=6;\
	p "<$(((I1<I2)?(I2>I3)?(I3<I4)?(I4<I5)?(I5*=I5):(I4*=I4):(I3*=I3):I2*=I2:I1*=I1))>"
	e "5<$I1><$I2><$I3><$I4><$I5>"
s I1=2 I2=3 I3=4 I4=5 I5=6;\
	p "<$(((I1<I2)?(I2>I3)?(I3<I4)?(I4<I5)?(I5*=I5):(I4*=I4):(I3*=I3):(I2*=I2):I1*=I1))>"
	e "6<$I1><$I2><$I3><$I4><$I5>"
s I1=2 I2=3 I3=4 I4=5 I5=6;\
	p "<$(((I1<I2)?(I2>I3)?(I3<I4)?(I4<I5)?I5*=I5:I4*=I4:(I3*=I3):(I2*=I2):(I1*=I1)))>"
	e "7<$I1><$I2><$I3><$I4><$I5>"
s I1=2 I2=3 I3=4 I4=5 I5=6;\
	p "<$(((I1<I2)?(I2>I3)?(I3<I4)?(I4<I5)?I5*=I5:I4*=I4:I3*=I3:(I2*=I2):(I1*=I1)))>"
	e "8<$I1><$I2><$I3><$I4><$I5>"
s I1=2 I2=3 I3=4 I4=5 I5=6;\
	p "<$(((I1<I2)?(I2>I3)?(I3<I4)?(I4<I5)?I5*=I5:I4*=I4:I3*=I3:I2*=I2:(I1*=I1)))>"
	e "9<$I1><$I2><$I3><$I4><$I5>"
e '= T8'
s I1=2 I2=3 I3=4 I4=5;\
	p "<$(( (I1 < I2) ? ((I2 > I3) ? I3 *= I3 : I2 *= I2) : (I1 *= I1)))>"
	e "<$I1><$I2><$I3><$I4>"
s I1=2 I2=3 I3=4 I4=5;\
	p "<$(( (I1 < I2) ? ((I2 > I3) ? I3 *= I3 : (I2 *= I2)) : I1 *= I1))>"
	e "<$I1><$I2><$I3><$I4>"
e '= T9'
s I1=I2=+E+ I2=5;p "<$((I1))>"
	e "<$I1><$I2>"
s I1=I2=+E+ I2=5;p "<$((1?I1:++I2))>"
	e "<$I1><$I2>"
s I1=I2=+E+ I2=5;p "<$((I2,(1?I1:++I2)))>"
	e "<$I1><$I2>"
s I1=+E+ I2=6 I3=+E+;p "<$((0?I1=10:(0?I3:I2=12)))>"
	e "<$I1><$I2><$I3>"
s I1=+E+ I2=+E+ I3=7;p "<$((0?I1=10:(1?I3:I2=12)))>"
	e "<$I1><$I2><$I3>"
e '= T10'
s I1=+E+ I2=1+1;p "<$((1?I1:I2))>";e "<$I1><$I2>"
s I1=1+1 I2=+E+;p "<$((0?I1:I2))>";e "<$I1><$I2>"
s I1=+E+ I2=1+1;p "<$((1?I1+=1:(I2=2)))>";e "<$I1><$I2>"
e '= T11'
s I1=1 I2=2 I3=3 I4=+E+;p "<$((0?I1?I2:I3:I4))>";e "<$I1><$I2><$I3><$I4>"
s I1=+E+ I2=2 I3=3 I4=4;p "<$((1?I1?I2:I3:I4))>";e "<$I1><$I2><$I3><$I4>"
s I1=1 I2=+E+ I3=3 I4=4;p "<$((1?I1?I2:I3:I4))>";e "<$I1><$I2><$I3><$I4>"
s I1=0 I2=2 I3=+E+ I4=4;p "<$((1?I1?I2:I3:I4))>";e "<$I1><$I2><$I3><$I4>"
s I1=5;p "<I1=$((xa ((512 + 511) & ~511) >> 9))>";e "<$I1>"
e '= T12'
e "<$((1?44/0:99))>"
e "<$((1?4**-1:99))>"
e "<$((1?4**-10:99))>"
e '= T13'
e"<$((0,1,2,0?(3,4):(((5,0)))?0?0?0?6:7:8:9:10?11?(12?(13?(0?+14:-14):0:0):0):0?15:0?16:17?18:0))>"
e"<$((0,1,2,0?(3,4):(((5,0)))?0?0?0?6:7:8:9:10?11?((12?((13?(((0?+14:-14))):0)):0)):0?15:0?16:17?18:0))>"
	__EOT
	#}}}

	< ./tarith-bad.in ${MAILX} ${ARGS} \
		-Y 'commandalias ca \\commandalias' \
		-Y 'ca p \\echon' -Y 'ca e \\echo' -Y 'ca s \\set' \
		> ./tarith-bad 2>${EX}
	ck arith-bad 0 ./tarith-bad '2499728120 477' '4230090043 18590'

	</dev/null ${MAILX} ${ARGS} -Y '
define x {
	\local pp :$((myvar=1+1))
	\vars myvar
}
\vars myvar
\call x
\vars myvar' \
	> ./tarith-local 2>${E0}
	cke0 arith-local 0 ./tarith-local '455497105 40'

	t_epilog "${@}"
} #}}}

t_commandalias() { #{{{
	t_prolog "${@}"

	<< '__EOT' ${MAILX} ${ARGS} > ./t1 2>${E0}
commandalias echo echo hoho
echo stop.
commandalias X Xx
commandalias Xx XxX
commandalias XxX XxXx
commandalias XxXx XxXxX
commandalias XxXxX XxXxXx
commandalias XxXxXx echo huhu
commandalias XxXxXxX echo huhu
X
commandalias XxXxXx XxXxXxX
X
uncommandalias echo
commandalias XxXxXx echo huhu
X
__EOT

	cke0 1 0 ./t1 '1638809585 36'

	t_epilog "${@}"
} #}}}

t_posix_compat() { #{{{
	t_prolog "$@"

	#{{{ In POSIX C181 standard order
	<< '__EOT' $MAILX $ARGS 2>$E0 | $sed -e 's/:.*$//' > ./tabbrev
echon alias/a\ ; ? a; echon group/g\ ; ?g
echon alternates/alt\ ; ? alt
echon chdir/ch\ ; ? ch
echon copy/c\ ; ? c; echon Copy/C\ ; ?C
echon delete/d\ ; ? d
echon discard/di\ ; ? di; echon ignore/ig\ ; ?ig
echon echo/ec\ ; ? ec
echon edit/e\ ; ? e
echon exit/ex\ ; ? ex; echon xit/x\ ; ?x
echon file/fi\ ; ? fi; echon folder/fold\ ; ?	fold
echon followup/fo\ ; ? fo; echon Followup/F\ ; ?F
echon from/f\ ; ? f
echon headers/h\ ; ? h
echon help/hel\ ; ? hel
echon hold/ho\ ; ? ho; echon preserve/pre\ ; ? pre
echon if/i\ ; ? i; echon else/el\ ; ? el; echon endif/en\ ; ? en
echon list/l\ ; ? l
echon mail/m\ ; ? m
echon mbox/mb\ ; ? mb
echon next/n\ ; ? n
echon pipe/pi\ ; ? pi
echon Print/P\ ; ? P; echon Type/T\ ; ? T
echon print/p\ ; ? p; echon type/t\ ; ? t
echon quit/q\ ; ? q
echon Reply/R\ ; ? R
echon reply/r\ ; ? r
echon retain/ret\ ; ? ret
echon save/s\ ; ? s; echon Save/S\ ; ? S
echon set/se\ ; ? se
echon shell/sh\ ; ? sh
echon size/si\ ; ? si
echon source/so\ ; ? so
echon touch/tou\ ; ? tou
echon unalias/una\ ; ? una
echon undelete/u\ ; ? u
echon unset/uns\ ; ? uns
echon visual/v\ ; ? v
echon write/w\ ; ? w
__EOT
	#}}}
	cke0 abbrev 0 ./tabbrev '1012680481 968'

	# keep in sync with manual and okeys enum TODO auto-generate from posix=1
	</dev/null $MAILX -:/ -Sdotlock-disable $OKEY_BLTIN_ADAS -X '
var allnet asksub askbcc askcc autoprint # a
var bang cmd crt debug dot escape flipr folder # b-f
var header hold ignore ignoreeof indentprefix # g-i
var keep keepsave metoo outfolder # j-o
var page prompt quiet record # p-r
var save screen sendwait showto Sign sign # s
var toplines # t-z
xit
' > ./tvardefs 2>$E0
	cke0 vardefs 0 ./tvardefs '3246029352 599'

	t_epilog "$@"
} #}}}
#}}}

# Basics {{{
t_shcodec() { #{{{
	t_prolog "${@}"

	#{{{ XXX the first needs to be checked, it is quite dumb as such
	<< '__EOT' ${MAILX} ${ARGS} > ./t1 2>${E0}
commandalias e shcodec e
commandalias d shcodec d
commandalias x ec '"$?/$^ERRNAME"'
e abcd
x
d abcd
x
e a'b'c'd'
x
d a'b'c'd'
x
e a"b"c"d"
x
d a"b"c"d"
x
e a$'b'c$'d'
x
d a$'b'c$'d'
x
e 'abcd'
x
d 'abcd'
x
e "abcd"
x
d "abcd"
x
e $'abcd'
x
d $'abcd'
x
# same but with >
commandalias y ec '"$?/$^ERRNAME $res"'
>res e abcd
y
eval d "$res"
x
>res d abcd
y
eval d "$res"
x
>res e a'b'c'd'
y
eval d "$res"
x
>res d a'b'c'd'
y
eval d "$res"
x
>res e a"b"c"d"
y
eval d "$res"
x
>res d a"b"c"d"
y
eval d "$res"
x
>res e a$'b'c$'d'
y
eval d "$res"
x
>res d a$'b'c$'d'
y
eval d "$res"
x
>res e 'abcd'
y
eval d "$res"
x
>res d 'abcd'
y
eval d "$res"
x
>res e "abcd"
y
eval d "$res"
x
>res d "abcd"
y
eval d "$res"
x
>res e $'abcd'
y
eval d "$res"
x
>res d $'abcd'
y
eval d "$res"
x
#
>res e a b\ c d
y
eval d "$res"
x
>res d a b\ c d
y
>res e ab cd
y
eval d "$res"
x
>res d 'ab cd'
y
>res e a 'b c' d
y
eval d "$res"
x
>res d a 'b c' d
y
>res e a "b c" d
y
eval d "$res"
x
>res d a "b c" d
y
>res e a $'b c' d
y
eval d "$res"
x
>res d a $'b c' d
y
#
>res e 'a$`"\'
y
eval d "$res"
x
>res d 'a$`"\'
y
>res e "a\$\`'\"\\"
y
eval d "$res"
x
>res d "a\$\`'\"\\"
y
>res e $'a\$`\'\"\\'
y
eval d "$res"
x
>res d $'a\$`\'\"\\'
y
>res e $'a\$`\'"\\'
y
eval d "$res"
x
>res d $'a\$`\'"\\'
y
#
se diet=curd
>res e a${diet}c
y
eval d "$res"
x
eval >res e a${diet}c
y
eval d "$res"
x
>res e "a${diet}c"
y
eval d "$res"
x
eval >res e "a${diet}c"
y
eval d "$res"
x
__EOT
	#}}}
	cke0 1 0 ./t1 '3316745312 1241'

	if [ -z "${UTF8_LOCALE}" ]; then
		t_echoskip '[!unicode:no UTF-8 locale]'
	elif have_feat multibyte-charsets; then
		#{{{
		<< '__EOT' LC_ALL=${UTF8_LOCALE} ${MAILX} ${ARGS} > ./tunicode 2>${E0}
shcodec e täst
shcodec +e täst
shcodec d $'t\u00E4st'
shcodec e aՍc
shcodec +e aՍc
shcodec d $'a\u054Dc'
shcodec e a𝕂c
shcodec +e a𝕂c
shcodec d $'a\U0001D542c'
__EOT
		#}}}
		cke0 unicode 0 ./tunicode '1175985867 77'
	else
		t_echoskip '[!unicode:!MULTIBYTE-CHARSETS]'
	fi

	t_epilog "${@}"
} #}}}

t_ifelse() { #{{{
	t_prolog "${@}"

	#{{{
	<< '__EOT' ${MAILX} ${ARGS} > ./teasy 2>${E0}
commandalias e \\echo
set i=0
if [ $i -eq 0 ]
	e 0
	se i=1
eli [ $i -ne 0 ]
	e 1
	se i=2
els
	se i=3
	e 2
end
e "=$i"
se i=10
if [ $i -eq 0 ]
	e 0
	se i=1
eli [ $i -ne 0 ]
	e 1
	se i=2
els
	se i=3
	e 2
end
e "=$i"
se i=10
if [ $i -eq 0 ]
	e 0
	se i=1
eli [ $i -ne 10 ]
	e 1
	se i=2
els
	se i=3
	e 2
end
e "=$i"
#
set i=0
if 1
	if 0
		if [ $i -eq 0 ]
			e 0
			se i=1
		eli [ $i -ne 0 ]
			e 1
			se i=2
		els
			se i=3
			e 2
		end
		e "=$i"
	en
en
e "==$i"
se i=10
if 1
	if 0
		se i=5
		define x {
			#
		}
	els
		se i=10
		if [ $i -eq 0 ]
			e 0
			se i=1
			define x {
				#
			}
		eli [ $i -ne 0 ]
			e 1
			se i=2
			define x {
				#
			}
		els
			se i=3
			e 2
			define x {
				#
			}
		end
		define x {
			#
		}
		e "=$i"
	en
en
e "==$i"
__EOT
	#}}}
	cke0 easy 0 ./teasy '1243020683 28'

	#{{{
	<< '__EOT' ${MAILX} ${ARGS} > ./tshexpign 2>${E0}
commandalias e \\echo
se i=0
if [ $((i+=10)) -eq 10 ]
	e 0
eli [ $((++i)) -eq 11 ]
	e 1
els
	:$((i+=40))
	e 2
en
e "=$i"
set i=0
if [ $((i+=10)) -eq 1 ]
	e 0
eli [ $((++i)) -eq 11 ]
	e 1
els
	:$((i+=40))
	e 2
en
e "=$i"
se i=0
if [ $((i+=10)) -eq 1 ]
	e 0
eli [ $((i++)) -eq 11 ]
	e 1
els
	:$((i+=40))
	e 2
en
e "=$i"
#
se i=0
if 1
	if 0
		if [ $((i+=10)) -eq 10 ]
			e 0
		eli [ $((++i)) -eq 11 ]
			e 1
		els
			:$((i+=40))
			e 2
		en
	en
en
e "=$i"
set i=0
if 1
	if 0
		:$((i=5))
	els
		if [ $((i+=10)) -eq 10 ]
			e 0
		eli [ $((++i)) -eq 11 ]
			e 1
		els
			:$((i+=40))
			e 2
		en
	en
en
e "=$i"
__EOT
	#}}}
	cke0 shexpign 0 ./tshexpign '1174905124 27'

	<< '__EOT' ${MAILX} ${ARGS} > ./tbadsyn 2>${EX}
commandalias ca \\commandalias
ca ec \\echo
ca el \\else\;ec
ca f \\endif
if !;ec 1a;el 1b;f
if [ ! && a == hey ];ec 2a;el 2b;f
if true && ! ! ! ! ! ! ! ! !;ec 3a;el 3b;f
if true && [ true ] [ true ];ec 4a;el 4b;f
if [ -n == -n ];ec 5a;el 5b;f
if -n == -n;ec 6a;el 6b;f
if [ == ];ec 7a;el 7b;f
if [ == [;ec 8a;el 8b;f
__EOT
	ck0 badsyntax 0 ./tbadsyn '2718347745 864'

	#{{{
	<< '__EOT' ${MAILX} ${ARGS} > ./tgoodsyn 2>${E0}
commandalias e \\echo
commandalias f \\endif
if ! false;e y1.1;f
if [ ! != x ];e y1.2;f
if [ ! == ! ];e y1.3;f
if [ & == & ];e y1.4;f
if [ | == | ];e y1.5;f
if [ & != | ];e y1.6;f
if [ | != & ];e y1.7;f
#
if [ && == && ];e y1.8;f
if [ || == || ];e y1.9;f
if [ && != || ];e y1.10;f
if [ || != && ];e y1.11;f
#
if '[' == [;e y1.12;f
set i=[
if ! ! $i == [;e y1.13;f
if ! \[ != [;e y1.14;f
if [ '[' == [ ];e y1.15;f
if [ ! ! $'\x5B' == [ ];e y1.16;f
if [ ! $'\u5B' != [ ];e y1.17;f
if [ [ [ \[ == [ ] ] ];e y1.18;f
#
if ] == ];e y1.19;f
if ! ! ] == ];e y1.20;f
if ! ] != ];e y1.21;f
if [ ] == ] ];e y1.22;f
if [ ! ! ] == ] ];e y1.23;f
if [ ! ] != ] ];e y1.24;f
if [ [ [ ] == ] ] ] ];e y1.25;f
#
if '[' != ];e y1.26;f
set i=[
if ! ! $i != ];e y1.27;f
if ! \[ == ];e y1.28;f
if [ '[' != ] ];e y1.29;f
if [ ! ! $'\x5B' != ] ];e y1.30;f
if [ ! $'\u5B' == ] ];e y1.31;f
if [ [ [ ! \[ == ] ] ] ];e y1.32;f
##
if ! false;e y2.1;f
if ! != x;e y2.2;f
if ! ! ! != x;e y2.3;f
if ! == !;e y2.4;f
if & == &;e y2.5;f
if | == |;e y2.6;f
if & != |;e y2.7;f
if | != &;e y2.8;f
#
if && == &&;e y2.9;f
if || == ||;e y2.10;f
if && != ||;e y2.11;f
if || != &&;e y2.12;f
if ! && != &&;e y2.13;f
if ! || != ||;e y2.14;f
if ! && == ||;e y2.15;f
if ! || == &&;e y2.16;f
##
if [ ! false ];e y2.20;f
if [ ! != x ];e y2.21;f
if ! [ ! ! != x ] ;e y2.22;f
if [ ! == ! ];e y2.23;f
if [ & == & ];e y2.24;f
if [ | == | ];e y2.25;f
if [ & != | ];e y2.26;f
if [ | != & ];e y2.27;f
#
if [ && == && ];e y2.28;f
if [ || == || ];e y2.29;f
if [ && != || ];e y2.30;f
if [ || != && ];e y2.31;f
if ! ! [ && == && ];e y2.32;f
if [ ! [ ! || == || ] ];e y2.33;f
if ! [ ! && != || ];e y2.34;f
if [ ! ! || != && ];e y2.35;f
##
if [ && == && ] && [ && == && ];e y3.1;f
if [ || == || ] || [ || == || ];e y3.2;f
if [ && != || ] && [ && != || ];e y3.3;f
if [ || != && ] || [ || != && ];e y3.4;f
#
if && == && && && == &&;e y4.1;f
if || == || || || == ||;e y4.2;f
if && != || && && != ||;e y4.3;f
if || != && || || != &&;e y4.4;f
##
if [ '' -lt 1 ];e y10.1;f
## (examplary: binaries are all alike in our eyes)
if == == ==;e y20.1;f
if == != !=;e y20.2;f
if != == !=;e y20.3;f
if != != ==;e y20.4;f
# (quoting binaries is not needed)
if [ '==' == == ];e y21.1;f
set i===
if [ $i == == ];e y21.2;f
if [ == == == ];e y21.3;f
if [ == != != ];e y21.4;f
if [ != == != ];e y21.5;f
if [ != != == ];e y21.6;f
#
if ! '==' == ==;el;e y22.1;f
set i===
if ! $i == ==;el;e y22.2;f
if ! == == ==;el;e y22.3;f
if ! == != !=;el;e y22.4;f
if ! != == !=;el;e y22.5;f
if ! != != ==;el;e y22.6;f
#
if ! [ '==' == == ];el;e y23.1;f
set i===
if ! [ $i == == ];el;e y23.2;f
if [ ! == == == ];el;e y23.3;f
if [ ! == != != ];el;e y23.4;f
if ! [ != == != ];el;e y23.5;f
if ! [ != != == ];el;e y23.6;f
#
if [ ! '==' == == ];el;e y24.1;f
set i===
if [ ! $i == == ];el;e y24.2;f
if [ ! == == == ];el;e y24.3;f
if [ ! ! == != != ];el;e y24.4;f
if [ ! != == != ];el;e y24.5;f
if [ ! != != == ];el;e y24.6;f
##
if -n [;e y30.1;f
if -n ];e y30.2;f
if -n &&;e y30.3;f
if -n ||;e y30.4;f
if ! -z [;e y31.1;f
if ! -z ];e y31.2;f
if ! -z &&;e y31.3;f
if ! -z ||;e y31.4;f
##
if -n ==;e y32.1;f
if [ -n == ];e y32.2;f
if [ '-n' == -n ];e y32.3;f
if \-n == -n;e y32.4;f
if -n == && true;e y32.5;f
if \-n == -n && true;e y32.6;f
if -$'\u6E' == ] || true;e y32.7;f
if [ [ [ -n == ] ] ];e y32.8;f
if [ [ [ -$'\x6e' == -n ] ] ];e y32.9;f
if [ '-n' != ] && true ];e y32.10;f
if [ -$'\x6e' == ] ] || true;e y32.11;f
if [ [ \-n == ] ] ] || true;e y32.12;f
if [ [ \-n == ] ] || true ];e y32.13;f
#
if ! ! -n ==;e y33.1;f
if ! [ ! -n == ];e y33.2;f
if ! [ ! \-n == -n ];e y33.3;f
if ! ! \-n == -n;e y33.4;f
if ! ! -n == && true;e y33.5;f
if ! ! \-n == -n && true;e y33.6;f
if ! \-n == ] && true;e y33.7;f
if ! ! [ ! [ ! [ -n == ] ] ];e y33.8;f
if ! ! [ ! [ ! [ \-n == -n ] ] ];e y33.9;f
if [ ! \-n == ] && true ];e y33.10;f
if [ ! \-n == ] ] && true;e y33.11;f
if ! ! [ ! [  \-n == ] ] ] && true;e y33.12;f
if ! ! [ [ \-n != ] ] && true ];e y33.13;f
#
if [ = = = ];e y40;f
if [ = == = ];e y41;f
__EOT
	#}}}
	cke0 goodsyntax 0 ./tgoodsyn '3800596256 794'

	<< '__EOT' ${MAILX} ${ARGS} > ./tNnZz_whiteout 2>${E0}
\if -N xyz; ec 1.err-1; \
\elif ! -Z xyz;ec 1.err-2;\
\elif -n "$xyz"	  ;	 	ec 1.err-3	;	  \
\elif ! -z "$xyz"	 	 ;	 	  ec 1.err-4   ;	 \
\else;ec 1.ok;\
\end
\se xyz
\i ! -N xyz; ec 2.err-1; \
\eli -Z xyz;ec 2.err-2;\
\eli -n $xyz	  ;	 	ec 2.err-3	 ; 	  \
\eli ! -z $xyz		 ;		  ec 2.err-4   ;	 \
\el;ec 2.ok;\
\en
\se xyz=notempty
\if ! -N xyz; ec 3.err-1; \
\eli -Z xyz;ec 3.err-2;\
\eli ! -n $xyz;ec 3.err-3;\
\eli -z $xyz;ec 3.err-4;\
\el;ec 3.ok;\
\en
\if $xyz != notempty;ec 4.err-1;else;ec 4.ok;\end
\if $xyz == notempty;ec 5.ok;else;ec 5.err-1;\end
__EOT
	cke0 NnZz_whiteout 0 ./tNnZz_whiteout '4280687462 25'

	#{{{ # TODO t_ifelse: individual tests as for NnZz_whiteout
	# Nestable conditions test
	<< '__EOT' ${MAILX} ${ARGS} > ./tnormal 2>${E0}
if 0
	ec 1.err
else
	ec 1.ok
endif
if 1
	ec 2.ok
else
	ec 2.err
endif
if [ "$dietcurd" != "" ]
	ec 3.err
else
	ec 3.ok
endif
set dietcurd=yoho
if $'\$dietcurd' != ""
	ec 4.ok
else
	ec 4.err
endif
if "$dietcurd" == 'yoho'
	ec 5.ok
else
	ec 5.err
endif
if $'\$dietcurd' ==? 'Yoho'
	ec 5-1.ok
else
	ec 5-1.err
endif
if $dietcurd == 'Yoho'
	ec 5-2.err
else
	ec 5-2.ok
endif
if $dietcurd != 'yoho'
	ec 6.err
else
	ec 6.ok
endif
if $dietcurd !=?case 'Yoho'
	ec 6-1.err
else
	ec 6-1.ok
endif
if $dietcurd != 'Yoho'
	ec 6-2.ok
else
	ec 6-2.err
endif
# Nesting
if faLse
	ec 7.err1
	if tRue
		ec 7.err2
		if yEs
			ec 7.err3
		else
			ec 7.err4
		endif
		ec 7.err5
	endif
	ec 7.err6
else
	ec 7.ok7
	if YeS
		ec 7.ok8
		if No
			ec 7.err9
		else
			ec 7.ok9
		endif
		ec 7.ok10
	else
		ec 7.err11
		if yeS
			ec 7.err12
		else
			ec 7.err13
		endif
	endif
	ec 7.ok14
endif
if r
	ec 8.ok1
	if R
		ec 8.ok2
	else
		ec 8.err2
	endif
	ec 8.ok3
else
	ec 8.err1
endif
if s
	ec 9.err1
else
	ec 9.ok1
	if S
		ec 9.err2
	else
		ec 9.ok2
	endif
	ec 9.ok3
endif
# `elif'
if $dietcurd == 'yohu'
	ec 10.err1
elif $dietcurd == 'yoha'
	ec 10.err2
elif $dietcurd == 'yohe'
	ec 10.err3
elif $dietcurd == 'yoho'
	ec 10.ok1
	if $dietcurd == 'yohu'
		ec 10.err4
	elif $dietcurd == 'yoha'
		ec 10.err5
	elif $dietcurd == 'yohe'
		ec 10.err6
	elif $dietcurd == 'yoho'
		ec 10.ok2
		if $dietcurd == 'yohu'
			ec 10.err7
		elif $dietcurd == 'yoha'
			ec 10.err8
		elif $dietcurd == 'yohe'
			ec 10.err9
		elif $dietcurd == 'yoho'
			ec 10.ok3
		else
			ec 10.err10
		endif
	else
		ec 10.err11
	endif
else
	ec 10.err12
endif
# integer
set dietcurd=10
if $dietcurd -lt 11
	ec 11.ok1
	if $dietcurd -gt 9
		ec 11.ok2
	else
		ec 11.err2
	endif
	if $dietcurd -eq 10
		ec 11.ok3
	else
		ec 11.err3
	endif
	if $dietcurd -ge 10
		ec 11.ok4
	else
		ec 11.err4
	endif
	if $dietcurd -le 10
		ec 11.ok5
	else
		ec 11.err5
	endif
	if $dietcurd -ge 11
		ec 11.err6
	else
		ec 11.ok6
	endif
	if $dietcurd -ge?satu -0xFFFFFFFFFFFFFFFF1
		ec 11.err7
	else
		ec 11.ok7
	endif
else
	ec 11.err1
endif
set dietcurd=Abc
if $dietcurd < aBd
	ec 12.ok1
	if $dietcurd >? abB
		ec 12.ok2
	else
		ec 12.err2
	endif
	if $dietcurd ==?case aBC
		ec 12.ok3
	else
		ec 12.err3
	endif
	if $dietcurd >=?ca AbC
		ec 12.ok4
	else
		ec 12.err4
	endif
	if $dietcurd <=? ABc
		ec 12.ok5
	else
		ec 12.err5
	endif
	if $dietcurd >=?case abd
		ec 12.err6
	else
		ec 12.ok6
	endif
	if $dietcurd <=? abb
		ec 12.err7
	else
		ec 12.ok7
	endif
else
	ec 12.err1
endif
if $dietcurd < aBc
	ec 12-1.ok
else
	ec 12-1.err
endif
if $dietcurd <? aBc
	ec 12-2.err
else
	ec 12-2.ok
endif
if $dietcurd > ABc
	ec 12-3.ok
else
	ec 12-3.err
endif
if $dietcurd >? ABc
	ec 12-3.err
else
	ec 12-3.ok
endif
if $dietcurd =%?case aB
	ec 13.ok
else
	ec 13.err
endif
if $dietcurd =% aB
	ec 13-1.err
else
	ec 13-1.ok
endif
if $dietcurd =%? bC
	ec 14.ok
else
	ec 14.err
endif
if $dietcurd !% aB
	ec 15-1.ok
else
	ec 15-1.err
endif
if $dietcurd !%? aB
	ec 15-2.err
else
	ec 15-2.ok
endif
if $dietcurd !% bC
	ec 15-3.ok
else
	ec 15-3.err
endif
if $dietcurd !%? bC
	ec 15-4.err
else
	ec 15-4.ok
endif
if $dietcurd =% Cd
	ec 16.err
else
	ec 16.ok
endif
if $dietcurd !% Cd
	ec 17.ok
else
	ec 17.err
endif
set diet='ab c' curd='ab c'
if "$diet" == "$curd"
	ec 18.ok
else
	ec 18.err
endif
set diet='ab c' curd='ab cd'
if "$diet" != "$curd"
	ec 19.ok
else
	ec 19.err
endif
# 1. Shitty grouping capabilities as of today
unset diet curd ndefined
if [ [ false ] || [ false ] || [ true ] ] && \
		[ [ false ] || [ true ] ] && \
		[ yes ]
	ec 20.ok
else
	ec 20.err
endif
if [ [ [ [ 0 ] || [ 1 ] ] && [ [ 1 ] || [ 0 ] ] ] && [ 1 ] ] && [ yes ]
	ec 21.ok
else
	ec 21.err
endif
if [ [ 1 ] || [ 0 ] || [ 0 ] || [ 0 ] ]
	ec 22.ok
else
	ec 22.err
endif
if [ [ 1 ] || [ 0 ] || [ 0 ] || [ 0 ] || [ [ 1 ] ] ]
	ec 23.ok
else
	ec 23.err
endif
if [ [ 1 ] || [ 0 ] || [ 0 ] || [ 0 ] || [ [ 1 ] ] || [ 1 ] ] && [ no ]
	ec 24.err
else
	ec 24.ok
endif
if [ [ 1 ] || [ 0 ] || [ 0 ] || [ 0 ] || [ [ 1 ] ] || [ 1 ] ] \
		&& [ no ] || [ yes ]
	ec 25.ok
else
	ec 25.err
endif
if [ [ [ [ [ [ [ 1 ] ] && [ 1 ] ] && [ 1 ] ] && [ 1 ] ] ] && [ 1 ] ]
	ec 26.ok
else
	ec 26.err
endif
if [ [ [ [ [ [ [ 1 ] ] && [ 1 ] ] && [ 1 ] ] && [ 1 ] ] ] && [ 0 ] ]
	ec 27.err
else
	ec 27.ok
endif
if [ [ [ [ [ [ [ 1 ] ] && [ 1 ] ] && [ 0 ] ] && [ 1 ] ] ] && [ 1 ] ]
	ec 28.err
else
	ec 28.ok
endif
if [ [ [ [ [ [ [ 0 ] ] && [ 1 ] ] && [ 1 ] ] && [ 1 ] ] ] && [ 1 ] ]
	ec 29.err
else
	ec 29.ok
endif
if [ 1 ] || [ 0 ] || [ 0 ] || [ 0 ] && [ 0 ]
	ec 30.err
else
	ec 30.ok
endif
if [ 1 ] || [ 0 ] || [ 0 ] || [ 0 ] && [ 1 ]
	ec 31.ok
else
	ec 31.err
endif
if [ 0 ] || [ 0 ] || [ 0 ] || [ 1 ] && [ 0 ]
	ec 32.err
else
	ec 32.ok
endif
if [ 0 ] || [ 0 ] || [ 0 ] || [ 1 ] && [ 1 ]
	ec 33.ok
else
	ec 33.err
endif
if [ 0 ] || [ 0 ] || [ 0 ] || [ 1 ] && [ 0 ] || [ 1 ] && [ 0 ]
	ec 34.err
else
	ec 34.ok
endif
if [ 0 ] || [ 0 ] || [ 0 ] || [ 1 ] && [ 0 ] || [ 1 ] && [ 1 ]
	ec 35.ok
else
	ec 35.err
endif
set diet=yo curd=ho
if [ [ $diet == 'yo' ] && [ $curd == 'ho' ] ] && \
		[ -N ndefined || -n "$ndefined" || \
		! -Z ndefined || ! -z "$ndefined" ]
	ec 36.err
else
	ec 36.ok
endif
set ndefined
if [ [ $diet == 'yo' ] && [ $curd == 'ho' ] ] && \
		-N ndefined && ! -n "$ndefined" && \
		! -Z ndefined && -z "$ndefined"
	ec 37.ok
else
	ec 37.err
endif
# 2. Shitty grouping capabilities as of today
unset diet curd ndefined
if [ false || false || true ] && [ false || true ] && yes
	ec 40.ok
else
	ec 40.err
endif
if [ [ [ 0 || 1 ] && [ 1 || 0 ] ] && 1 ] && [ yes ]
	ec 41.ok
else
	ec 41.err
endif
if [ 1 || 0 || 0 || 0 ]
	ec 42.ok
else
	ec 42.err
endif
if [ 1 || 0 || 0 || 0 || [ 1 ] ]
	ec 43.ok
else
	ec 43.err
endif
if [ 1 || 0 || 0 || 0 || [ 1 ] || 1 ] && no
	ec 44.err
else
	ec 44.ok
endif
if [ 1 || 0 || 0 || 0 || 1 || [ 1 ] ] && no || [ yes ]
	ec 45.ok
else
	ec 45.err
endif
if [ [ [ [ [ [ 1 ] && 1 ] && 1 ] && 1 ] ] && [ 1 ] ]
	ec 46.ok
else
	ec 46.err
endif
if [ [ [ [ [ [ 1 ] && 1 ] && 1 ] && [ 1 ] ] ] && 0 ]
	ec 47.err
else
	ec 47.ok
endif
if [ [ [ [ [ [ [ 1 ] ] && 1 ] && 0 ] && [ 1 ] ] ] && 1 ]
	ec 48.err
else
	ec 48.ok
endif
if [ [ [ [ [ [ 0 ] && 1 ] && 1 ] && 1 ] ] && 1 ]
	ec 49.err
else
	ec 49.ok
endif
if 1 || 0 || 0 || 0 && 0
	ec 50.err
else
	ec 50.ok
endif
if 1 || 0 || 0 || 0 && 1
	ec 51.ok
else
	ec 51.err
endif
if 0 || 0 || 0 || 1 && 0
	ec 52.err
else
	ec 52.ok
endif
if 0 || 0 || 0 || 1 && 1
	ec 53.ok
else
	ec 53.err
endif
if 0 || 0 || 0 || 1 && 0 || 1 && 0
	ec 54.err
else
	ec 54.ok
endif
if 0 || 0 || 0 || 1 && 0 || 1 && 1
	ec 55.ok
else
	ec 55.err
endif
set diet=yo curd=ho
if [ $diet == 'yo' && $curd == 'ho' ] && \
		[ -N ndefined || -n "$ndefined" || \
			! -Z ndefined || ! -z "$ndefined" ]
	ec 56.err
else
	ec 56.ok
endif
if [ $diet == 'yo' && $curd == 'ho' && \
		[ [ -N ndefined || -n "$ndefined" || \
			! -Z ndefined || ! -z "$ndefined" ] ] ]
	ec 57.err
else
	ec 57.ok
endif
set ndefined
if [ $diet == 'yo' && $curd == 'ho' ] && \
		-N ndefined && ! -n "$ndefined" && \
		! -Z ndefined && -z "$ndefined"
	ec 57.ok
else
	ec 57.err
endif
if $diet == 'yo' && $curd == 'ho' && ! -Z ndefined
	ec 58.ok
else
	ec 58.err
endif
if [ [ [ [ [ [ $diet == 'yo' && $curd == 'ho' && -N ndefined ] ] ] ] ] ]
	ec 59.ok
else
	ec 59.err
endif
# Some more en-braced variables
set diet=yo curd=ho
if ${diet} == ${curd}
	ec 70.err
else
	ec 70.ok
endif
if "${diet}" != "${curd}"
	ec 71.ok
else
	ec 71.err
endif
if $diet == ${curd}
	ec 72.err
else
	ec 72.ok
endif
if ${diet} == $curd
	ec 73.err
else
	ec 73.ok
endif
# Unary !
if ! 0 && ! ! 1 && ! ! ! ! 2 && 3
	ec 80.ok
else
	ec 80.err
endif
if ! 0 && ! [ ! 1 ] && ! [ ! [ ! [ ! 2 ] ] ] && 3
	ec 81.ok
else
	ec 81.err
endif
if [ ! 0 ] && [ ! [ ! 1 ] ] && [ ! [ ! [ ! [ ! [ 2 ] ] ] ] ] && 3
	ec 82.ok
else
	ec 82.err
endif
if [ ! 0 ] && [ ! [ ! 1 ] ] && [ ! [ ! [ ! [ ! [ 2 ] ] ] ] ] && ! 3
	ec 83.err
else
	ec 83.ok
endif
if [ ! 0 ] && [ ! [ ! 1 ] ] && ! [ [ ! [ ! [ ! [ 2 ] ] ] ] ] && ! 3
	ec 84.err
else
	ec 84.ok
endif
if [ ! 0 ] && ! [ ! [ ! 1 ] ] && [ ! [ ! [ ! [ ! [ 2 ] ] ] ] ] && 3
	ec 85.err
else
	ec 85.ok
endif
if ! [ ! 0 ] && [ ! [ ! 1 ] ] && [ ! [ ! [ ! [ ! [ 2 ] ] ] ] ] && 3
	ec 86.err
else
	ec 86.ok
endif
if [ ! 0 ] && [ ! [ ! 1 ] ] && [ ! [ ! [ ! [ ! [ 2 ] ] ] ] ] || 3
	ec 87.ok
else
	ec 87.err
endif
if [ ! 0 ] && [ ! ! [ ! ! 1 ] ] && [ ! ! [ ! ! [ ! ! [ ! ! [ 2 ] ] ] ] ]
	ec 88.ok
else
	ec 88.err
endif
# Unary !, odd
if ! 0 && ! ! 1 && ! ! ! 0 && 3
	ec 90.ok
else
	ec 90.err
endif
if ! 0 && ! [ ! 1 ] && ! [ ! [ ! [ 0 ] ] ] && 3
	ec 91.ok
else
	ec 91.err
endif
if [ ! 0 ] && [ ! [ ! 1 ] ] && [ ! [ ! [ ! [ [ 0 ] ] ] ] ] && 3
	ec 92.ok
else
	ec 92.err
endif
if [ ! 0 ] && [ ! [ ! 1 ] ] && [ ! [ ! ! [ ! [ ! 0 ] ] ] ] && ! 3
	ec 93.err
else
	ec 93.ok
endif
if [ ! 0 ] && [ ! [ ! 1 ] ] && ! [ ! [ ! [ ! [ ! 0 ] ] ] ] && 3
	ec 94.ok
else
	ec 94.err
endif
if [ ! 0 ] && ! [ ! [ ! 1 ] ] && [ ! ! [ ! [ ! [ ! [ 0 ] ] ] ] ] && 3
	ec 95.err
else
	ec 95.ok
endif
if ! [ ! 0 ] && [ ! [ ! 1 ] ] && [ ! [ ! [ ! [ ! ! 0 ] ] ] ] && 3
	ec 96.err
else
	ec 96.ok
endif
if [ ! 0 ] && [ ! [ ! 1 ] ] && [ ! [ ! [ ! [ ! [ ! 0 ] ] ] ] ] || 3
	ec 97.ok
else
	ec 97.err
endif
if [ ! 0 ] && [ ! ! [ ! ! 1 ] ] && [ ! ! [ ! ! [ ! ! [ ! [ 0 ] ] ] ] ]
	ec 98.ok
else
	ec 98.err
endif
__EOT
	#}}}
	cke0 normal 0 ./tnormal '1688759742 719'

	if have_feat regex; then
		#{{{
		<< '__EOT' ${MAILX} ${ARGS} > ./tregex 2>${E0}
se dietcurd=yoho
if $dietcurd =~ '^yo.*'
	ec 1.ok
els
	ec 1.err
end
if "$dietcurd" =~ '^Yo.*'
	ec 1-1.err
els
	ec 1-1.ok
end
if $dietcurd =~?case '^Yo.*'
	ec 1-2.ok
els
	ec 1-2.err
end
if $dietcurd =~ '^yOho.+'
	ec 2.err
els
	ec 2.ok
end
if $dietcurd !~? '.*Ho$'
	ec 3.err
els
	ec 3.ok
end
if $dietcurd !~ '.+yohO$'
	ec 4.ok
els
	ec 4.err
end
if [ $dietcurd !~?cas '.+yoho$' ]
	ec 5.ok
els
	ec 5.err
end
if ! [ "$dietcurd" =~?case '.+yoho$' ]
	ec 6.ok
els
	ec 6.err
end
if ! ! [ $'\$dietcurd' !~? '.+yoho$' ]
	ec 7.ok
els
	ec 7.err
end
if ! [ ! [ $dietcurd !~? '.+yoho$' ] ]
	ec 8.ok
els
	ec 8.err
end
if [ ! [ ! [ $dietcurd !~? '.+yoho$' ] ] ]
	ec 9.ok
els
	ec 9.err
end
if ! [ ! [ ! [ $dietcurd !~ '.+yoho$' ] ] ]
	ec 10.err
els
	ec 10.ok
end
if !	! ! $dietcurd !~ '.+yoho$'
	ec 11.err
els
	ec 11.ok
end
if !	! ! $dietcurd =~ '.+yoho$'
	ec 12.ok
els
	ec 12.err
end
if ! [ ! ! [ ! [ $dietcurd !~ '.+yoho$' ] ] ]
	ec 13.ok
els
	ec 13.err
end
se diet=abc curd='^abc$'
if $diet =~ $curd
	ec 14.ok
els
	ec 14.err
end
se diet=abc curd='^abcd$'
if "$diet" !~ $'\$curd'
	ec 15.ok
els
	ec 15.err
end
__EOT
		#}}}
		cke0 regex 0 ./tregex '1115671789 95'

		#{{{
		<<- '__EOT' ${MAILX} ${ARGS} > ./tregex-match 2>${E0}
		commandalias x \\ec '"$?/$^ERRNAME.. $^?/$^#<$^0, <$^*>, <$^@>, $^1, $^2, $^3, $^4>"'
		commandalias e \\echoerr err:
		\if abrakadabra =~ (.+)ka.*; x; \else; e 1; \end
		\if abrakadabra =~ ^.*(ra)(.*)(ra)'$'; x; \else; e 2; \end
		\if abrakadabra !~ (.+)no.*; x; \else; e 3; \end
		\if bananarama =~?case (.*)NANA(.*); x; \else; e 4; \end
		__EOT
		#}}}
		cke0 regex-match 0 ./tregex-match '1075116293 219'
	else
		t_echoskip '[!regex,regex-match:!REGEX]'
	fi

	#{{{
	printf '' > ./tf1
	sleep ${FS_TIME_RES}
	printf '.' > ./tf2

	<< '__EOT' ${MAILX} ${ARGS} > ./tfops 2>${E0}
commandalias o \\echo
commandalias e \\end
\if -e tf1;o 1;e
\if -e tf1 && -f tf1;o 2;e
\if -e tf1 && -f tf1 && ! -s tf1;o 3;e
\if -e tf1 && -f? .;o 4;e
\if -e tf1 && -f? . && ! -s? -;o 5;e
\if -r tf1;o 6;e
\if -w tf1;o 7;e
\if -x .;o 8;e
\if tf1 -ef tf1;o 9;e
\if ! tf1 -ef tf2;o 10;e
\if tf2 -ef tf2;o 11;e
\if tf1 -ot tf2;o 12;e
\if ! tf2 -ot tf1;o 13;e
\if tf2 -nt tf1;o 14;e
__EOT
	#}}}
	cke0 fileops 0 ./tfops '571055761 33'

	#{{{
	<< '__EOT' ${MAILX} ${ARGS} > ./tsubst_flag_output 2>${E0}
\uns i;
\if -z $i;\ec 1;\el;\ec 1e;\en
\if -n $i;\ec 2e;\el;\ec 2;\en
\if $i = $i;\ec 3;\el;\ec 3e;\en
\if $i != $i;\ec 4e;\el;\ec 4;\en
\if $i = '';\ec 5;\el;\ec 5e;\en
\if $i -eq 0;\ec 6;\el;\ec 6e;\en
\if $i -ne 0;\ec 7e;\el;\ec 7;\en
define x {
	if $* = '10 + 10'; ec 8; el; ec 8e; en
}
call x 10 + 10
\se i=1
\if 8 -eq $((++i)) || 2 -eq $((i++)) || 9 -eq $((++i));\ec y=i=4=$i;\el;\ec n=i!=4=$i;\en
__EOT
	#}}}
	cke0 subst_flag_output 0 ./tsubst_flag_output '1639301785 24'

	t_epilog "${@}"
} #}}}

t_call_xcall_scope() { #{{{
	t_prolog "${@}"

	t__scope_monster > ./tscope.in

	<./tscope.in ${MAILX} ${ARGS} >./tnscope 2>${E0}
	cke0 nscope 0 ./tnscope '3962150483 819'

	<./tscope.in ${MAILX} ${ARGS} -SSCOPE=local >./tlocal 2>${E0}
	cke0 local 0 ./tlocal '191972668 885'

	<./tscope.in ${MAILX} ${ARGS} -SSCOPE=our >./tour 2>${E0}
	cke0 our 0 ./tour '3263504530 899'

	# (xxx revealed environ link scope bugs t_environ() did not catch) {{{
	<< '__EOT' ${MAILX} ${ARGS} >./tft 2>${E0}
define 1 {
	x 1>; eval our "$C1" 2; x 1<
}
define 2 {
	x 2>; our environ link j; set j=j2 DEAD=d2; x 2=; eval "$C2" 3; x 2<
}
define 3 {
	# (j remains in env)
	x 3>; our environ set i=i3 _S_MAILX_TEST=MXT3; local unset j; x 3=; eval "$C1" 4; x 3<
}
define 4 {
	# (j env link still exists)
	x 4>; our unset asksub; local set j=j4x toplines=4; our set j=j4; x 4=; eval "$C2" 5; x 4<
}
define 5 {
	x 5>; our set toplines=5; x 5=; eval local "$C1" 6; x 5<
}
define 6 {
	x 6>; environ link i toplines; set toplines=6 i=i6 DEAD=d6; x 6=; eval "$C2" 7; x 6<
}
define 7 {
	x 7>; environ unset j; unset i; x 7=; x 7<
}
commandalias x \
	'eval !printf \"sh i<\$i> j<\$j> D<\$DEAD> MXT<\$_S_MAILX_TEST>\";\
	echo " / <$0> i<$i> j<$j> D<$DEAD> as<$asksub> tl<$toplines> MXT<$_S_MAILX_TEST>"'
environ unset i j;se asksub toplines=4 j=j1 _S_MAILX_TEST=mxt1;x
se C1=call C2=xcall;ec;ec C1=call C2=xcall;call 1;x ==1
se toplines=8 j=J1 _S_MAILX_TEST=MXT1 C1=xcall C2=call;ec;ec C1=xcall C2=call;call 1;x ==2
se toplines=10 j=J3 _S_MAILX_TEST=mxt3 C1=call C2=call;ec;ec C1=call C2=call;call 1;x ==3
se toplines=12 j=J4 _S_MAILX_TEST=MXT4 C1=xcall C2=xcall;ec;ec C1=xcall C2=xcall;call 1;x ==4
__EOT
	#}}}
	cke0 forest 0 ./tft '1917268724 6062'

	t_epilog "${@}"
} #}}}

t_call_ret() { #{{{
	t_prolog "${@}"

	#{{{
	<< '__EOT' ${MAILX} ${ARGS} > ./t1 2>${E0}
define w1 {
	echon ">$1 "
	local pp : $((i = $1 + 1))
	if $i -le 42
		local pp : $((j = i & 7))
		if $j -eq 7; ec .; en
		call w1 "$i"
		local se i=$? k=$!
		: $((j = i & 7))
		echon "<$1/$i/$k "
		if $j -eq 7; ec .; en
	els
		ec "! The end for $1"
	end
	return $1
}
# Transport $?/$! up the call chain
define w2 {
	echon ">$1 "
	local pp : $((i = $1 + 1))
	if $1 -lt 42
		call w2 "$i"
		local se i=$? j=$! k=$^ERRNAME
		echon "<$1/$i/$k "
		return $i $j ^ $((i + j))
	else
		ec "! The end for $1"
		return $i $^ERR-BUSY ^ $((i + 1))
	end
	echoerr au
}
# Up and down it goes
define w3 {
	echon ">$1/$2 "
	local pp : $((i = $1 + 1))
	if $1 -lt 42
		call w3 "$i" "$2"
		local se i=$? j=$!
		local pp : $((k = $1 - $2))
		if $k -eq 21
			: $((i = $1 + 1, j = $2 + 1))
			ec "# <$i/$j> .. "
			call w3 "$i" "$j"
			se i=$? j=$!
		end
		eval echon "\"<\$1=\$i/\$^ERRNAME-$j\""
		return $i $j ^ $^1 $^2 $^3 $^4
	els
		ec "! The end for $1=$i/$2"
		if -n $2
			return $i $^ERR-DOM ^ $i $((i + 1))
		el
			return $i $^ERR-BUSY ^ $i $((i + 2))
		en
	end
	echoerr au
}
define nada {
	return ^
}
commandali x 'ec "?=$? !=$^ERRNAME ^?=$^? ^#=$^# ^*<$^*> ^@<$^@> ^0=$^0 ^1=$^1 ^2=$^2 ^3=$^3"; ec -----;'
call w1 0; x
call nada; x
call w2 0; x
call nada; x
call w3 0 1; x
call nada; x
__EOT
	#}}}
	cke0 1 0 ./t1 '4226571465 6228'

	t_epilog "${@}"
} #}}}

t_macro_param_shift() { #{{{
	t_prolog "${@}"

	#{{{
	<< '__EOT' ${MAILX} ${ARGS} > ./t1 2>${EX}
commandalias x 'ec "n<$n>s<$s>,?<$?><$^ERRNAME>,#<$#>,*<$*>,@<$@>"'
define t {
	local se n=$1 s=$2 ie=$3
	if -n "$ie"
		se ie=ignerr
	en
	shift 3
	x
	eval "$ie" shift "${s}"2
	x
	shift "${s}"0
	x
	if $# -gt 0
		shift "${s}"1
	en
	x;ec
}
#uns errexit
call t 1.1 - '' 1
call t 1.2 - '' 1 2
call t 1.3 - '' 1 2 3
call t 1.4 - '' 1 2 3 4
se errexit
call t 2.1 - ' ' 1
call t 2.2 - ' ' 1 2
call t 2.3 - ' ' 1 2 3
call t 2.4 - ' ' 1 2 3 4
uns errexit
call t 3.1 '' '' 1
call t 3.2 '' '' 1 2
call t 3.3 '' '' 1 2 3
call t 3.4 '' '' 1 2 3 4
se errexit
call t 4.1 '' ' ' 1
call t 4.2 '' ' ' 1 2
call t 4.3 '' ' ' 1 2 3
call t 4.4 '' ' ' 1 2 3 4
#
call t X.Y '' '' 1
__EOT
	#}}}
	ck 1 1 ./t1 '3671555072 2480' '1985631949 292'

	#{{{
	<< '__EOT' ${MAILX} ${ARGS} > ./t2 2>${EX}
commandalias x 'ec "n<$n>s<$s>,?<$?><$^ERRNAME>,^#<$^#>,^*<$^*>,^@<$^@>"'
define c {
	local se i=$1 j=$2
	if -n $j; se j=" $j"; en
	se j=$i$j
	if $((--i)) -gt 0; xcall c "$i" "$j"; en
	eval return ^ "$j"
}
define t {
	local se n=$1 s=$2 ie=$3
	call c "$4"
	if -n $ie
		se ie=ignerr
	en
	eval "$ie" shift ^ ${s}2
	x
	shift ^ "${s}"0
	x
	if $^# -gt 0
		shift ^ ${s}1
	en
	x;ec
}
#uns errexit
call t 1.1 - '' 1
call t 1.2 - '' 2
call t 1.3 - '' 3
call t 1.4 - '' 4
se errexit
call t 2.1 - ' ' 1
call t 2.2 - ' ' 2
call t 2.3 - ' ' 3
call t 2.4 - ' ' 4
uns errexit
call t 3.1 '' '' 1
call t 3.2 '' '' 2
call t 3.3 '' '' 3
call t 3.4 '' '' 4
se errexit
call t 4.1 '' ' ' 1
call t 4.2 '' ' ' 2
call t 4.3 '' ' ' 3
call t 4.4 '' ' ' 4
#
call t X.Y '' '' 1
__EOT
	#}}}
	ck 2 1 ./t2 '3023576362 1908' '1985631949 292'

	t_epilog "${@}"
} #}}}

t_localopts() { # v15-compat {{{
	t_prolog "${@}"

	#{{{ Nestable conditions test
	<< '__EOT' ${MAILX} ${ARGS} > ./t1 2>${E0}
define t2 {
	ec 'in: t2'
	se t2=t2
	ec "$t2"
}
define t1 {
	ec 'in: t1'
	se gv1=gv1
	localopts on
	se lv1=lv1 lv2=lv2 lv3=lv3
	call t2
	localopts off
	se gv2=gv2
	ec "$gv1 $lv1 ${lv2} ${lv3} ${gv2}, $t2"
}
define t0 {
	ec 'in: t0'
	call t1
	ec $gv1 $lv1 ${lv2} ${lv3} ${gv2}, $t2
	ec "$gv1 $lv1 ${lv2} ${lv3} ${gv2}, $t2"
}
account trouble {
	ec 'in: trouble'
	call t0
}
call t0
uns gv1 gv2
account trouble
ec active trouble: $gv1 $lv1 ${lv2} ${lv3} ${gv2}, $t3
account null
ec active null: $gv1 $lv1 ${lv2} ${lv3} ${gv2}, $t3

define ll2 {
	localopts "$1"
	se x=2
	ec "ll2=$x"
}
define ll1 {
	se y=$1; shift; eval localopts "$y"; localopts "$1"; shift
	se x=1
	ec "ll1.1=$x"
	call ll2 "$1"
	ec "ll1.2=$x"
}
define ll0 {
	se y=$1; shift; eval localopts "$y"; localopts "$1"; shift
	se x=0
	ec "ll0.1=$x"
	call ll1 "$y" "$@"
	ec "ll0.2=$x"
}
define llx {
	ec "----- $1: $2 -> $3 -> $4"
	ec "ll-1.1=$x"
	eval localopts "$1"
	call ll0 "$@"
	ec "ll-1.2=$x"
	uns x
}
define lly {
	call llx 'call off' on on on
	call llx 'call off' off on on
	call llx 'call off' on off on
	call llx 'call off' on off off
	localopts call-fixate on
	call llx 'call-fixate on' on on on
	call llx 'call-fixate on' off on on
	call llx 'call-fixate on' on off on
	call llx 'call-fixate on' on off off
	uns x;localopts call on
	call llx 'call on' on on on
	call llx 'call on' off on on
	call llx 'call on' on off on
	call llx 'call on' on off off
}
call lly
__EOT
	#}}}
	cke0 1 0 ./t1 '4016155249 1246'

	t_epilog "${@}"
} #}}}

t_environ() { #{{{
	t_prolog "${@}"

	#{{{
	<< '__EOT' EK1=EV1 EK2=EV2 ${MAILX} ${ARGS} > ./t1 2>${EX}
se bang
ec "we: EK1<$EK1> EK2<$EK2> EK3<$EK3> EK4<$EK4> NEK5<$NEK5>"
!echo "shell: EK1<$EK1> EK2<$EK2> EK3<$EK3> EK4<$EK4> NEK5<$NEK5>"
varshow EK1 EK2 EK3 EK4 NEK5

ec environ set EK3 EK4, set NEK5
environ set EK3=EV3 EK4=EV4
se NEK5=NEV5
ec "we: EK1<$EK1> EK2<$EK2> EK3<$EK3> EK4<$EK4> NEK5<$NEK5>"
!!\!
varshow EK1 EK2 EK3 EK4 NEK5

ec removing NEK5 EK3
uns NEK5
environ unset EK3
ec "we: EK1<$EK1> EK2<$EK2> EK3<$EK3> EK4<$EK4> NEK5<$NEK5>"
!!\!
varshow EK1 EK2 EK3 EK4 NEK5

ec changing EK1, EK4
se EK1=EV1_CHANGED EK4=EV4_CHANGED
ec "we: EK1<$EK1> EK2<$EK2> EK3<$EK3> EK4<$EK4> NEK5<$NEK5>"
!!\!
varshow EK1 EK2 EK3 EK4 NEK5

ec link games EK4
environ link EK4
ec "$?/$!/$^ERRNAME"
environ unlink EK4
ec "$?/$!/$^ERRNAME"
se EK4=.EV4
varshow EK4
environ lookup EK4
ec "$?/$!/$^ERRNAME"
!!\!
environ link EK4
ec "$?/$!/$^ERRNAME"
varshow EK4
environ lookup EK4
ec "$?/$!/$^ERRNAME"
!!\!

ec rechanging EK1, EK4
set EK1=EV1 EK4=EV4
echo "we: EK1<$EK1> EK2<$EK2> EK3<$EK3> EK4<$EK4> NEK5<$NEK5>"
!!\!
varshow EK1 EK2 EK3 EK4 NEK5

echo unset all
unset EK1 EK2 EK4
echo "we: EK1<$EK1> EK2<$EK2> EK3<$EK3> EK4<$EK4> NEK5<$NEK5>"
!!\!
varshow EK1 EK2 EK3 EK4 NEK5
__EOT
	#}}}
	ck 1 0 ./t1 '2715218197 1331' '40081036 60'

	# (xxx t_call_scope() revealed link scope bugs years after that one) {{{
	<< '__EOT' ${MAILX} ${ARGS} > ./t2 2>${EX}
define l4 {
	ec --l4-in;show
	eval "$1" environ unlink LK1
	eval "$1" environ unset EK1
	local se LK1=LK1_L4
	ec --l4-ou;show
}
define l3 {
	ec --l3-in;show
	se LK1=LK1_L3 EK1=EK1_L3
	ec --l3-mid;show
	call l4 our
	ec --l3-preou;show
	local xcall l4
}
define l3.local {
	ec --l3.local-in;show
	local set LK1=LK1_L3.local
	ec --l3.local-ou;show
}
define l2 {
	ec --l2-in;show
	se LK1=LK1_L2 EK1=EK1_L2
	ec --l2-mid-1;show
	call l3
	ec --l2-mid-2;show
	call l3.local
	ec --l2-ou;show
}
define l1 {
	ec --l1-in;show
	environ set LK1=LK1_L1 EK1=EK1_L1
	environ link LK1
	ec --l1-mid;show
	local call l2
	ec --l1-ou;show
}
commandalias show \
	'ec "LK1=$LK1 EK1=$EK1";\
	varshow LK1 EK1;\
	!echo shell" LK1<$LK1> EK1<$EK1>"'
environ set EK1=EV1 noLK1
echoerr pre
environ link LK1
echoerr post
ec --toplevel-in; show
call l1
echo --toplevel-ou; show
__EOT
	#}}}
	ck 2 0 ./t2 '2028138132 1821' '3634674220 117'

	# Rather redundant, but came up during tests so let's use it
	if have_feat cmd-vexpr; then
		#{{{
		${cat} << '__EOT' > ./t3_4_5.dat
set recu=0
define du {
	echon "1 only env (outer) du=$du":; var du; !echo sh=$du
	local set du=au
	echon "2 only local (au) du=$du:"; var du; !echo sh=$du
	environ link du
	echon "3 also env linked du=$du:"; var du; !echo sh=$du
	>recu vexpr + "$recu" 1
	if $recu -eq 1
		echo ----------------RECURSION STARTS
		call du
		echon "----------------RECURSION ENDS: du=$du:"; var du; !echo sh=$du
	end
	local unset du
	echon "4 local ($recu) unset du=$du:"; var du; !echo sh=$du
	>recu vexpr + "$recu" 1
	set du=updated$recu
	echon "5 updated ($recu) du=$du:"; var du; !echo sh=$du
}
echon "outer-1 du=$du:"; var du; !echo sh=$du
call du
echon "outer-2 du=$du:"; var du; !echo sh=$du
__EOT
		#}}}
		< ./t3_4_5.dat du=outer ${MAILX} ${ARGS} > ./t3 2>${E0}
		cke0 3 0 ./t3 '3778746136 711'

		unset du
		< ./t3_4_5.dat ${MAILX} ${ARGS} > ./t4 2>${EX}
		ck 4 0 ./t4 '1243820518 559' '71541870 134'

		< ./t3_4_5.dat ${MAILX} ${ARGS} -Y 'set du=via-y' > ./t5 2>${E0}
		cke0 5 0 ./t5 '3094640490 700'
	else
		t_echoskip '3-5:[!CMD_VEXPR]'
	fi

	#{{{ lookup
	unset du
	<< '__EOT' ${MAILX} ${ARGS} > ./t6 2>${EX}
commandalias x echon '"$?/$^ERRNAME; du=$du; d1=$d1:";var du'
environ lookup du
x
>d1 environ lookup du
x
environ set du=1
environ lookup du
x
>d1 environ lookup du
x
echoerr pre
>{d+} environ lookup du
x
__EOT
	#}}}
	ck 6 0 ./t6 '1502695313 170' '1393421074 106'

	t_epilog "${@}"
} #}}}

t_loptlocenv() { #{{{
	t_prolog "${@}"

	# (xxx) call_xcall_scope():forest later found bugs, that not: drop? {{{
	${cat} << '__EOT' > t.rc
set _x=x
define r5 {
	# Break a link, too
	our env unlink zz; local se zz=BLA
	echon 'ln-broken: '; vars zz; !echo ln-broken, shell" zz=$zz"
}
define r4 {
	if $# -eq 1
		ec "--r4-${1}-in";show
		call r5
		echon 'ln-restored: '; vars zz; !echo ln-restored, shell" zz=$zz"
	end
	our env unset zz
	local se noasksub notoplines noxy yz=YZ! zz=!ZY no_S_MAILX_TEST
	if $# -eq 2 && "$2" -ge 50
		ec "--r4-${1}-ou";show
		return
	end
	local pp : $((i += $2 + 1))
	ec "--r4-stress-${1}-$i"
	eval "${_x}call" r4 "$1" "$i"
}
define r3 {
	ec --r3-in;show
	local se asksub toplines=21 xy=huhu yz=vu zz=uv _S_MAILX_TEST=wadde
	ec --r3-mid;show
	call r4 1
	se _x=
	ec --r3-mid-2;show
	call r4 2
	ec --r3-ou;show
}
define r2 {
	ec --r2-in;show
	local uns asksub toplines xy yz _S_MAILX_TEST
	ec --r2-prexcall;show
	xcall r3
}
define r1 {
	ec --r1-in;show
	se xy=bye
	local se asksub=du toplines=10 _S_MAILX_TEST=gelle
	our env set yz=cry zz=yrc
	ec --r1-mid;show
	local call r2
	ec --r1-ou;show
}
define r0 {
	ec --r0-in;show
	uns asksub
	ec --r0-mi;show
	local call r1
	ec --r0-ou;show
}
commandalias show \
	'ec "as=$asksub tl=$toplines xy=$xy yz=$yz zz=$zz MT=$_S_MAILX_TEST";\
	vars asksub toplines xy yz zz _S_MAILX_TEST;\
	!echo shell" a=$ask tl=$toplines xy=$xy yz=$yz zz=$zz MT=$_S_MAILX_TEST"'
ec 'test asserts asksub tl=5 noxy noyz no_S_MAILX_TEST'
vars asksub toplines xy yz _S_MAILX_TEST
if $? -ne 0; ec Error; el; echo OK; en
se asksub toplines=4 xy=hi _S_MAILX_TEST=trabbel
env set yz=fi
env link zz
ec --toplevel-in; show
call r0
ec --toplevel-ou; show
__EOT
	#}}}
	</dev/null MAILRC=./t.rc ask= zz=if ${MAILX} ${ARGS} -:u \
		-X ec\ --Xcommline\;show > ./t1 2>${EX}
	ck 1 0 ./t1 '2508342830 5572' '337581153 67'

	</dev/null MAILRC=./t.rc ask= zz=if ${MAILX} ${ARGS} -:u \
		-X ec\ --Xcommline\;show -S noasksub -S toplines=7 > ./t2 2>${E0}
	cke0 2 0 ./t2 '1120976797 5689'

	# (mta frozen via -S for -A)
	#{{{
	${cat} << '__EOT' > t.rc
\se g=
\acc a1 {
	\call a1
}
\def a1 {
	\se al=al1 g=g1
	\xcall ax p1
}
\acc a2 {
	\call a2
}
\def a2 {
	\se al=al2 g=g2
	\xcall ax p2
}
\acc a3 {
	\xcall a3
}
\def a3 {
	\se al=al3 g=g3
	\xcall ax p3
}
\def ax {
	\se password=$1 mta=ju$1 z=hu$1
}
\def s {
	\ec "--s:$1 password<$password> mta<$mta> al<$al> g<$g> z<$z>"
}
__EOT
	#}}}
	</dev/null MAILRC=./t.rc ${MAILX} ${ARGS} -Aa1 -:u \
		-Y 'call s a1' -Y 'acc null' \
		-Y 'call s null' -Y 'acc a2' \
		-Y 'call s a2' -Y 'acc null' \
		-Y 'call s null' -Y 'acc a3' \
		-Y 'call s a3' -Y 'acc null' \
		-Y 'call s null' > ./t3 2>${E0}
	cke0 3 0 ./t3 '3242667002 285'

	t_epilog "${@}"
} #}}}

t_csop() { #{{{
	t_prolog "$@"

	if have_feat cmd-csop; then :; else
		t_echoskip '[!CMD_CSOP]'
		t_epilog "$@"
		return
	fi

	#{{{
	<< '__EOT' $MAILX $ARGS > ./t1 2>$EX
commandalias x ec '"$?/$^ERRNAME :$res:"'
ec ' #-2'
>res csop find you y;x
>res cso f you o;x
>res cso f you u;x
>res cso f you yo;x
>res cso f you ou;x
>res cso f you you;x
ec ' #-1'
>res cso f you Y;x
>res cso f? you Y;x
>res cso f?case you O;x
>res cso f? you U;x
>res cso f?ca you yO;x
>res cso f? you oU;x
>res cso f? you YoU;x
ec ' #0'
>res cso f 'bananarama' 'nana';x
>res cso f 'bananarama' 'bana';x
>res cso f 'bananarama' 'Bana';x
>res cso f 'bananarama' 'rama';x
ec ' #1'
>res cso f? 'bananarama' 'nana';x
>res cso f? 'bananarama' 'bana';x
>res cso f? 'bananarama' 'Bana';x
>res cso f? 'bananarama' 'rama';x
ec ' #2'
>res cso substring 'bananarama' 1;x
>res cso subs 'bananarama' 3;x
>res cso su 'bananarama' 5;x
>res cso s 'bananarama' 7;x
>res cso s 'bananarama' 9;x
>res cso s 'bananarama' 10;x
>res cso s 'bananarama' 1 3;x
>res cso s 'bananarama' 3 3;x
>res cso s 'bananarama' 5 3;x
>res cso s 'bananarama' 7 3;x
>res cso s 'bananarama' 9 3;x
>res cso s 'bananarama' 10 3;x
ec ' #3'
>res cso substring 'bananarama' -1;x
>res cso s 'bananarama' -3;x
>res cso s 'bananarama' -5;x
>res cso s 'bananarama' -7;x
>res cso s 'bananarama' -9;x
>res cso s 'bananarama' -10;x
>res cso s 'bananarama' 1 -3;x
>res cso s 'bananarama' 3 -3;x
>res cso s 'bananarama' 5 -3;x
>res cso s 'bananarama' 7 -3;x
>res cso s 'bananarama' 9 -3;x
>res cso s 'bananarama' 10 -3;x
ec ' #4'
>res cso trim 'Cocoon  Cocoon';x
>res cso t '  Cocoon  Cocoon 	  ';x
>res cso trim-front 'Cocoon  Cocoon';x
>res cso trim-f '  Cocoon  Cocoon 	  ';x
>res cso trim-end 'Cocoon  Cocoon';x
>res cso trim-e '  Cocoon  Cocoon 	  ';x
ec ' #5'
>res cso length abcde;x
>res cso len abcd;x
>res cso le abc;x
>res cso l ab;x
ec ' #6'
>res cso chr 65;x
>res cso ch 66;x
>res cso c 42;x
>res cso c 127;x
>res cso c -1;x
>res cso c 255;x
>res cso c 256;x
ec ' #7'
>res cso ord A;x
>res cso or B;x
>res cso o *;x
__EOT
	#}}}
	ck 1 0 ./t1 '839864922 928' '2559609720 143'

	t_epilog "$@"
} #}}}

t_vexpr() { #{{{
	t_prolog "${@}"

	if have_feat cmd-vexpr; then :; else
		t_echoskip '[!CMD_VEXPR]'
		t_epilog "${@}"
		return
	fi

	#{{{
	<< '__EOT' ${MAILX} ${ARGS} > ./tnumeric 2>${EX}
commandalias x \\echo '"$?/$^ERRNAME $res"'
commandalias X \\echoerr
echo ' #0.0'
>res vexpr = 9223372036854775807;x
X 0.0.1>
>res vexpr = 9223372036854775808;x
X 0.0.1<
>res vexpr = u9223372036854775808;x
>res vexpr =? 9223372036854775808;x
>res vexpr = -9223372036854775808;x
X 0.0.2>
>res vexpr = -9223372036854775809;x
X 0.0.2<
>res vexpr =?saturated -9223372036854775809;x
>res vexpr = U9223372036854775809;x
>res vexpr = 64#7__________;x
>res vexpr = 64#7@@@@@@@@@@;x
echo ' #0.1'
>res vexpr = 0b0111111111111111111111111111111111111111111111111111111111111111;x
X 0.1.1>
>res vexpr = s0b1000000000000000000000000000000000000000000000000000000000000000;x
X 0.1.1<
>res vexpr =? S0b10000000000000000000000000000000000000000000000000000000000000000;x
>res vexpr = U0b1000000000000000000000000000000000000000000000000000000000000000;x
>res vexpr = 0b1000000000000000000000000000000000000000000000000000000000000000;x
>res vexpr =? 0b1000000000000000000000000000000000000000000000000000000000000000;x
>res vexpr = -0b1000000000000000000000000000000000000000000000000000000000000000;x
X 0.1.2>
>res vexpr = S0b1000000000000000000000000000000000000000000000000000000000000001;x
X 0.1.2<
>res vexpr =? S0b1000000000000000000000000000000000000000000000000000000000000001;x
>res vexpr =? -0b1000000000000000000000000000000000000000000000000000000000000001;x
>res vexpr = U0b1000000000000000000000000000000000000000000000000000000000000001;x
echo ' #0.2'
>res vexpr = 0777777777777777777777;x
X 0.2.1>
>res vexpr =  S01000000000000000000000;x
X 0.2.1<
>res vexpr =? S01000000000000000000000;x
>res vexpr =  U01000000000000000000000;x
>res vexpr =  01000000000000000000000;x
>res vexpr =?satur 01000000000000000000000;x
>res vexpr = -01000000000000000000000;x
X 0.2.2>
>res vexpr = S01000000000000000000001;x
X 0.2.2<
>res vexpr =?sat S01000000000000000000001;x
>res vexpr = -01000000000000000000001;x
>res vexpr = U01000000000000000000001;x
echo ' #0.3'
>res vexpr = 0x7FFFFFFFFFFFFFFF;x
X 0.3.1>
>res vexpr = S0x8000000000000000;x
X 0.3.1<
>res vexpr =? S0x8000000000000000;x
>res vexpr = U0x8000000000000000;x
>res vexpr = 0x8000000000000000;x
>res vexpr =? 0x8000000000000000;x
>res vexpr = -0x8000000000000000;x
X 0.3.2>
>res vexpr = S0x8000000000000001;x
X 0.3.2<
>res vexpr =? S0x8000000000000001;x
>res vexpr = -0x8000000000000001;x
>res vexpr = u0x8000000000000001;x
X 0.3.3>
>res vexpr =  9223372036854775809;x
X 0.3.3<
>res vexpr =? 9223372036854775809;x
>res vexpr = u9223372036854775809;x
echo ' #1'
>res vexpr ~ 0;x
>res vexpr ~ 1;x
>res vexpr ~ -1;x
echo ' #1.1'
>res vexpr - 0;x
>res vexpr - 1;x
>res vexpr - -1;x
>res vexpr - -0xAFFE;x
>res vexpr - 0xAFFE;x
>res vexpr - u0x8000000000000001;x
>res vexpr - 0x8000000000000001;x
>res vexpr - 0x8000000000000001;x
X 1.1.1>
>res vexpr - 9223372036854775809;x
X 1.1.1<
>res vexpr -? 9223372036854775809;x
echo ' #1.2'
>res vexpr + 0;x
>res vexpr + 1;x
>res vexpr + -1;x
>res vexpr + -0xAFFE;x
>res vexpr + 0xAFFE;x
>res vexpr + u0x8000000000000001;x
>res vexpr + 0x8000000000000001;x
X 1.2.1>
>res vexpr + 9223372036854775809;x
X 1.2.1<
>res vexpr +? 9223372036854775809;x
echo ' #2'
>res vexpr + 0 0;x
>res vexpr + 0 1;x
>res vexpr + 1 1;x
echo ' #3'
>res vexpr + 9223372036854775807 0;x
X 3.1>
>res vexpr + 9223372036854775807 1;x
X 3.1<
>res vexpr +? 9223372036854775807 1;x
>res vexpr + 0 9223372036854775807;x
X 3.2>
>res vexpr + 1 9223372036854775807;x
X 3.2<
>res vexpr +? 1 9223372036854775807;x
echo ' #4'
>res vexpr + -9223372036854775808 0;x
X 4.1>
>res vexpr + -9223372036854775808 -1;x
X 4.1<
>res vexpr +? -9223372036854775808 -1;x
>res vexpr + 0 -9223372036854775808;x
X 4.2>
>res vexpr + -1 -9223372036854775808;x
X 4.2<
>res vexpr +? -1 -9223372036854775808;x
echo ' #5'
>res vexpr - 0 0;x
>res vexpr - 0 1;x
>res vexpr - 1 1;x
echo ' #6'
>res vexpr - 9223372036854775807 0;x
X 6.1>
>res vexpr - 9223372036854775807 -1;x
X 6.1<
>res vexpr -? 9223372036854775807 -1;x
>res vexpr - 0 9223372036854775807;x
>res vexpr - -1 9223372036854775807;x
X 6.2>
>res vexpr - -2 9223372036854775807;x
X 6.2<
>res vexpr -? -2 9223372036854775807;x
echo ' #7'
>res vexpr - -9223372036854775808 +0;x
X 7.1>
>res vexpr - -9223372036854775808 +1;x
X 7.1<
>res vexpr -? -9223372036854775808 +1;x
>res vexpr - 0 -9223372036854775808;x
X 7.2>
>res vexpr - +1 -9223372036854775808;x
X 7.2<
>res vexpr -? +1 -9223372036854775808;x
echo ' #8'
>res vexpr + -13 -2;x
>res vexpr - 0 0;x
>res vexpr - 0 1;x
>res vexpr - 1 1;x
>res vexpr - -13 -2;x
echo ' #9'
>res vexpr * 0 0;x
>res vexpr * 0 1;x
>res vexpr * 1 1;x
>res vexpr * -13 -2;x
echo ' #10'
X 10.1>
>res vexpr / 0 0;x
X 10.1<
>res vexpr / 0 1;x
>res vexpr / 1 1;x
>res vexpr / -13 -2;x
echo ' #11'
X 11.1>
>res vexpr % 0 0;x
X 11.1<
>res vexpr % 0 1;x
>res vexpr % 1 1;x
>res vexpr % -13 -2;x
echo ' #12'
>res vexpr pbase 10 u0x8000000000000001;x
>res vexpr pbase 16 0x8000000000000001;x
X 12.1>
>res vexpr pbase 16 s0x8000000000000001;x
X 12.1<
>res vexpr pbase 16 u0x8000000000000001;x
>res vexpr pbase 36 0x8000000000000001;x
>res vexpr pbase 36 u0x8000000000000001;x
>res vexpr pbase 64 0xF64D7EFE7CBD;x
>res vexpr pbase 64 0776767676767676767676;x
echo ' #13'
>res vexpr << 0 1;x
>res vexpr << 1 1;x
>res vexpr << 0x80 55;x
>res vexpr << 0x80 56;x
>res vexpr >>> 0xE000000000000000 56;x
>res vexpr >>> 0x8000000000000000 56;x
>res vexpr >>> 0x7F00000000000000 56;x
>res vexpr >> 0xE000000000000000 56;x
>res vexpr >> 0x8000000000000000 56;x
>res vexpr >> 0x7F00000000000000 56;x
X 13.1>
>res vexpr << 1 -1;x
X 13.1<
__EOT
	#}}}
	ck numeric 0 ./tnumeric '3600543675 2773' '2472071137 3247'

	if have_feat regex; then
		#{{{
		<< '__EOT' ${MAILX} ${ARGS} > ./tregex 2>${E0}
commandalias x echo '"$?/$^ERRNAME :$res:"'
echo ' #-2'
>res vexpr regex you y;x
>res vexpr regex you o;x
>res vexpr regex you u;x
>res vexpr regex you yo;x
>res vexpr regex you ou;x
>res vexpr regex you you;x
echo ' #-1'
>res vexpr regex you Y;x
>res vexpr regex? you Y;x
>res vexpr regex? you O;x
>res vexpr regex? you U;x
>res vexpr regex? you yO;x
>res vexpr regex? you oU;x
>res vexpr regex? you YoU;x
echo ' #0'
>res vexpr regex 'bananarama' 'nana';x
>res vexpr regex 'bananarama' 'bana';x
>res vexpr regex 'bananarama' 'Bana';x
>res vexpr regex 'bananarama' 'rama';x
echo ' #1'
>res vexpr regex? 'bananarama' 'nana';x
>res vexpr regex? 'bananarama' 'bana';x
>res vexpr regex? 'bananarama' 'Bana';x
>res vexpr regex? 'bananarama' 'rama';x
echo ' #2'
>res vexpr regex 'bananarama' '(.*)nana(.*)' '\${^1}a\${^0}u{\$^2}';x
>res vexpr regex 'bananarama' '(.*)bana(.*)' '\${^1}a\${^0}u\$^2';x
>res vexpr regex 'bananarama' 'Bana(.+)' '\$^1\$^0';x
>res vexpr regex 'bananarama' '(.+)rama' '\$^1\$^0';x
echo ' #3'
>res vexpr regex? 'bananarama' '(.*)nana(.*)' '\${^1}a\${^0}u{\$^2}';x
>res vexpr regex? 'bananarama' '(.*)bana(.*)' '\${^1}a\${^0}u\$^2';x
>res vexpr regex? 'bananarama' 'Bana(.+)' '\$^1\$^0';x
>res vexpr regex? 'bananarama' '(.+)rama' '\$^1\$^0';x
echo ' #4'
>res vexpr regex 'banana' '(club )?(.*)(nana)(.*)' '\$^1\${^2}\$^4\${^3}rama';x
>res vexpr regex 'Banana' '(club )?(.*)(nana)(.*)' '\$^1\$^2\${^2}\$^2\$^4\${^3}rama';x
>res vexpr regex 'Club banana' '(club )?(.*)(nana)(.*)' '\$^1\${^2}\$^4\${^3}rama';x
>res vexpr regex 'Club banana' '(club )?(.*)(nana)(.*)' '\$^1:\${^2}:\$^4:\${^3}';x
>res vexpr regex? 'Club banana' '(club )?(.*)(nana)(.*)' '\$^1:\${^2}:\$^4:\${^3}';x
echo ' #5'
__EOT
		#}}}
		cke0 regex 0 ./tregex '1617405672 590'
	else
		t_echoskip '[!regex:!REGEX]'
	fi

	#{{{
	<< '__EOT' ${MAILX} ${ARGS} > ./tagnostic 2>${E0}
commandalias x echo '"$?/$^ERRNAME :$res:"'
>res vexpr date-utc 1620942446;x
eval set "$res"
if 2021-5-13T21:47:26:May != "${dutc_year}-${dutc_month}-${dutc_day}T"\
	"$dutc_hour:$dutc_min:$dutc_sec:$dutc_month_abbrev"; echo ERROR; endif
>res vexpr epoch 2021 05 13 21 47 26;x
eval se "$res"
if 16209424460 != "$epoch_sec$epoch_nsec"; echo ERROR; endif
>res vexpr seconds 2021 05 13 21 47 26;x
if 1620942446 != "$res"; echo ERROR; endif
#
>res vexpr date-utc 0x1D30BE2E1FF;x
eval set "$res"
if 65535-12-31T23:59:59:Dec != "${dutc_year}-${dutc_month}-${dutc_day}T"\
	"$dutc_hour:$dutc_min:$dutc_sec:$dutc_month_abbrev"; echo ERROR; endif
>res vexpr epoch 65535 12 31 23 59 59;x
eval set "$res"
if 20059491455990 != "$epoch_sec$epoch_nsec"; echo ERROR; endif
#
>res vexpr date-utc 951786123;x
eval set "$res"
if 2000-2-29T1:2:3 != "${dutc_year}-${dutc_month}-${dutc_day}T"\
	"$dutc_hour:$dutc_min:$dutc_sec"; echo ERROR; endif
>res vexpr epoch 2000 02 29 01 02 03;x
eval set "$res"
if 9517861230 != "$epoch_sec$epoch_nsec"; echo ERROR; endif
#
>res vexpr date-utc 1582938123;x
eval set "$res"
if 2020-2-29T1:2:3 != "${dutc_year}-${dutc_month}-${dutc_day}T"\
	"$dutc_hour:$dutc_min:$dutc_sec"; echo ERROR; endif
>res vexpr epoch 2020 02 29 01 02 03;x
eval set "$res"
if 15829381230 != "$epoch_sec$epoch_nsec"; echo ERROR; endif
__EOT
	#}}}
	cke0 agnostic 0 ./tagnostic '138745713 622'

	t_epilog "${@}"
} #}}}

t_xcall_heavy() { #{{{
	t_prolog "${@}"

	t1() { #{{{
		<< '__EOT' ${MAILX} ${ARGS} -Smax=${2} > ./t1.${1} 2>${E0}
define work {
	echon "$1 "
	if "$3" == ""; local se l='local pp'; el; local se l; en
	eval "$l" : \$((i = "$1" + 1))
	if $i -le "$max"
		eval "$l" : \$((j = i & 7))
		if $j -eq 7
			echo .
		en
		eval "$l" \xcall work "\"$i\"" "\"$2\"" \"\$l\"
	en
	ec "! The end for $1/$2"
	if "$2" != ""
		return $i $^ERR-BUSY
	end
}
define xwork {
	\xcall work 0 "$2"
}
call work 0
ec "1: ?=$? !=$!"
call xwork
ec "2: ?=$? !=$!"
local xcall xwork
ec "3: ?=$? !=$^ERRNAME"
#
local call work 0 yes
ec "4: ?=$? !=$^ERRNAME"
call xwork 0 yes
ec "5: ?=$? !=$^ERRNAME"
__EOT
	} #}}}
	if [ -n "${KEEP_DATA}" ] || [ ${LOOPS_MAX} -eq ${LOOPS_BIG} ]; then
		t1 big ${LOOPS_BIG}
		cke0 1.big 0 ./t1.big '2492586545 47176'
	fi
	if [ -n "${KEEP_DATA}" ] || [ ${LOOPS_MAX} -eq ${LOOPS_SMALL} ]; then
		t1 small ${LOOPS_SMALL}
		cke0 1.small - ./t1.small '2786527999 3909'
	fi

	#{{{
	${cat} << '__EOT' > ./t.in
\define __w {
	\echon "$1 "
	local pp : $((i = $1 + 1))
	\if $i -le 111
		local pp : $((j = i & 7))
		\if $j -eq 7; \ec .; \end
		\xcall __w "$i" "$2"
	\end
	\ec "! The end for $1"
	\if $2 -eq 0
		\echoerr pre
		nonexistingcommand
		\echoerr post
		\echo would be err with errexit
		\return
	\end
	\echo calling exit
	\exit
}
\define work {
	\ec eins
	\call __w 0 0
	\ec "zwei, ?=$? !=$!"
	\local se errexit
	\ignerr call __w 0 0
	\ec "drei, ?=$? !=$^ERRNAME"
	\call __w 0 "$1"
	\ec "vier, ?=$? !=$^ERRNAME, this is an error"
}
\ignerr call work 0
\ec "outer 1, ?=$? !=$^ERRNAME"
xxxign \call work 0
\ec "outer 2, ?=$? !=$^ERRNAME, could be error if xxxign non-empty"
\call work 1
\ec "outer 3, ?=$? !=$^ERRNAME"
\ec this is definitely an error
__EOT
	#}}}
	< ./t.in ${MAILX} ${ARGS} -X'commandalias xxxign ignerr' > ./t2 2>${EX}
	ck 2 0 ./t2 '2293035624 3736' '723082170 715'

	< ./t.in ${MAILX} ${ARGS} -X'commandalias xxxign " "' > ./t3 2>${EX}
	ck 3 1 ./t3 '3857975724 2451' '782246248 530'

	##
	t__scope_monster > ./tscope.in

	<./tscope.in ${MAILX} ${ARGS} -SCALL1=xcall -SCALL2=call >./tnscope 2>${E0}
	cke0 nscope 0 ./tnscope '1512383453 687'

	<./tscope.in ${MAILX} ${ARGS} -SSCOPE=local -SCALL1=xcall -SCALL2=call >./tlocal 2>${E0}
	cke0 local 0 ./tlocal '4101514850 721'

	<./tscope.in ${MAILX} ${ARGS} -SSCOPE=our -SCALL1=xcall -SCALL2=call >./tour 2>${E0}
	cke0 our 0 ./tour '1862738759 735'

	t_epilog "${@}"
} #}}}

t_local_x_call_environ() { #{{{
	t_prolog "${@}"

	#{{{
	<< '__EOT' ${MAILX} ${ARGS} > ./t1 2>${E0}
\commandalias show '\
	\>x environ lookup DEAD;\
	\if "$DEAD" != dead.0 || "$x" != dead.0;\ec "1:$DEAD:$x";\en;\
	\>x environ lookup U;\
	\if "$U" != u.0 || "$x" != u.0;\ec "2 env[U=$x] U=$U";\en;\
	\>x env l N;\
	\if $? -eq 0;\ec "3:$N";\end;\
	\if "$N" != n.0;\ec "4:$N";\end'
define l2 {
	ec "----${1}l2"
	show
}
define l1 {
	eval "$1" se DEAD=dead.0 U=u.0 N=n.0 x
	ec --l1
	show
	call l2
	xcall l2 "$1"
}
define xl0 {
	eval "$1" xcall l1 "$2"
}
define l0 {
	local call l1 "$1"
}
define xi {
	se DEAD=dead.$1 U=u.$1 N=n.$1
}
define xo {
	ec "-top-${1}"
	ec "DEAD=$DEAD U=$U N=$N";varshow DEAD U N
	!echo shell" DEAD<$DEAD> U<$U> N<$N>"
}
commandalias xi call xi
commandalias xo call xo

environ uns N
se U=u.0
environ li U

xi 1;call l1;xo 1
xi 2;local call l1;xo 2
xi 3;call l1 local;xo 3

xi 4;call xl0;xo 4
xi 5;call xl0 local;xo 5
xi 6;call xl0 '' local;xo 6
xi 7;call xl0 local local;xo 7

xi 8;call l0;xo 8
xi 9;call l0 local;xo 9
__EOT
	#}}}
	cke0 1 0 ./t1 '368283413 1412'

	t_epilog "${@}"
} #}}}

t_vpospar() { #{{{
	t_prolog "${@}"

	# identical to t_call_xcall:ifs-basic-split, but *with* vpospar (and no =X= part) {{{
# proof ({{{
#a() {
#	b() { echo "b=$# 1<$1> 2<$2> 3<$3> 4<$4> 5<$5>"; }
#	set -- "$@"
#	echo $#
#	echo ,$1,$2,$3,$4,; b ,$1,$2,$3,$4,
#	echo ,$1$2$3$4,; b ,$1$2$3$4,
#	echo $1$2$3$4; b $1$2$3$4
#	echo ",$1,$2,$3,$4,"; b ",$1,$2,$3,$4,"
#	echo ",$1$2$3$4,"; b ",$1$2$3$4,"
#	echo "$1$2$3$4"; b "$1$2$3$4"
#	(IFS=:; echo $1$2$3$4; b $1$2$3$4)
#	(IFS=:; echo ,$1$2$3$4,; b ,$1$2$3$4,)
#	(IFS=; echo $1$2$3$4; b $1$2$3$4)
#	(IFS=; echo ,$1$2$3$4,; b ,$1$2$3$4,)
#	echo ,$*,; b ,$*,
#	echo $*; b $*
#	echo ",$*,"; b ",$*,"
#	echo "$*"; b "$*"
#	(IFS=:; echo ,$*,; b ,$*,)
#	(IFS=:; echo $*; b $*)
#	(IFS=:; echo ",$*,"; b ",$*,")
#	(IFS=:; echo "$*"; b "$*")
#	(IFS=; echo ,$*,; b ,$*,)
#	(IFS=; echo $*; b $*)
#	(IFS=; echo ",$*,"; b ",$*,")
#	(IFS=; echo "$*"; b "$*")
#}
#echo =1=
#a '  abc' 'def  ' '   ' geh
#echo =2=
#a '  ' '' '   ' '		'
#echo =3=
#a '' '' '' ''
#echo =4=
#a '' '' '' '' '' ''
#echo =5=
#a '' '' abc '' '' ''
#echo =6=
#a a '' b '' c
#}}}
	<< '__EOT' ${MAILX} ${ARGS} > ./tifs-basic-split 2>${E0}
commandali b call b
define b {
	ec "b=$# 1<$1> 2<$2> 3<$3> 4<$4> 5<$5>"
}
define a {
	vpospar se "$@"
	ec $#
	ec ,$1,$2,$3,$4,; b ,$1,$2,$3,$4,
	ec ,$1$2$3$4,; b ,$1$2$3$4,
	ec $1$2$3$4; b $1$2$3$4
	ec ",$1,$2,$3,$4,"; b ",$1,$2,$3,$4,"
	ec ",$1$2$3$4,"; b ",$1$2$3$4,"
	ec "$1$2$3$4"; b "$1$2$3$4"
	set ifs=:; ec $1$2$3$4; b $1$2$3$4; uns ifs
	set ifs=:; ec ,$1$2$3$4,; b ,$1$2$3$4,; uns ifs
	set ifs=; ec $1$2$3$4; b $1$2$3$4; uns ifs
	set ifs=; ec ,$1$2$3$4,; b ,$1$2$3$4,; uns ifs
	ec ,$*,; b ,$*,
	ec $*; b $*
	ec ",$*,"; b ",$*,"
	ec "$*"; b "$*"
	se ifs=:; ec ,$*,; b ,$*,; uns ifs
	se ifs=:; ec $*; b $*; uns ifs
	se ifs=:; ec ",$*,"; b ",$*,"; uns ifs
	se ifs=:; ec "$*"; b "$*"; uns ifs
	se ifs=; ec ,$*,; b ,$*,; uns ifs
	se ifs=; ec $*; b $*; uns ifs
	se ifs=; ec ",$*,"; b ",$*,"; uns ifs
	se ifs=; ec "$*"; b "$*"; uns ifs
}
ec =1=
call a '  abc' 'def  ' '   ' geh
ec =2=
call a '  ' '' '   ' '		'
ec =3=
call a '' '' '' ''
ec =4=
call a '' '' '' '' '' ''
ec =5=
call a '' '' abc '' '' ''
ec =6=
call a a '' b '' c
__EOT
	#}}}
	cke0 ifs-basic-split 0 ./tifs-basic-split '1429554156 5079'

	#{{{
# proof {{{
#a() {
#	b() {
#		echo "b=$# 1<$1> 2<$2> 3<$3> 4<$4> 5<$5> 6<$6> 7<$7> 8<$8> 9<$9> 10<${10}> 11<${11}> 12<${12}> 13<${13}> 14<${14}> 15<${15}> 16<${16}> 17<${17}> 18<${18}> 19<${19}>"
#	}
#	echo $#,1="$1"/$1,2="$2"/$2,3="$3"/$3,4="$4"/$4,5="$5"/$5,6="$6"/$6,'*'="$*"/$*,'@'="$@"/$@,
#	echo =1
#	b $#,1="$1"/$1,2="$2"/$2,3="$3"/$3,4="$4"/$4,5="$5"/$5,6="$6"/$6,'*'="$*"/$*,'@'="$@"/$@,
#	echo =2
#	echo $#,1= "$1" , $1 , 2= "$2" , $2 , 3= "$3" , $3 , 4= "$4" , $4 , 5= "$5" , $5 , 6= "$6" , $6 , '*=' "$*" , $* , '@=' "$@" , $@ ,
#	echo =3
#	b $#,1= "$1" , $1 , 2= "$2" , $2 , 3= "$3" , $3 , 4= "$4" , $4 , 5= "$5" , $5 , 6= "$6" , $6 , '*=' "$*" , $* , '@=' "$@" , $@ ,
#}
#echo 1
#echo "$*"$* $*
#echo 2
#a "$*"$* $*
#echo 3
#IFS=:;echo "$*"$* $*; a "$*"$* $*;unset IFS
#echo 4
#set -- a '' b c
#echo "$*"$* $*
#echo 5
#a "$*"$* $*
#echo 6
#IFS=': '; echo "$*"$* $*; a "$*"$* $*;unset IFS
#echo 7
#IFS=' :'; echo "$*"$* $*; a "$*"$* $*;unset IFS
#echo 8
#echo "$*"$* $*; a "$*"$* $*;unset IFS
#echo 9
#IFS=; echo "$*"$* $*; a "$*"$* $*;unset IFS
#echo 10
#IFS= ; echo "$*"$* $*; a "$*"$* $*;unset IFS
#echo 11
#IFS=$'\t'; echo "$*"$* $*; a "$*"$* $*;unset IFS
#echo 12
#IFS=$'\n'; echo "$*"$* $*; a "$*"$* $*;unset IFS
#echo 13
#IFS=$'\\'; echo "$*"$* $*; a "$*"$* $*;unset IFS
#echo 13.1
#IFS=; echo "$*"$* $*; a "$*"$* $*;unset IFS
#echo 14
#set -- '' '' ''
#echo 15
#echo "$*"$* $*
#echo 16
#a "$*"$* $*
#echo 17
#IFS=' '; echo "$*"$* $*; a "$*"$* $*;unset IFS
#echo 18
#IFS=:; echo "$*"$* $*; a "$*"$* $*;unset IFS
#echo 19
#IFS=$'\\'; echo "$*"$* $*; a "$*"$* $*;unset IFS
#echo 19.1
#IFS=; echo "$*"$* $*; a "$*"$* $*;unset IFS
#echo 20
#a $*
#echo 21
#a "$*"
#echo 22
#IFS=:; a $*;unset IFS
#echo 23
#IFS=:; a "$*";unset IFS
#echo 24
#set -- '' 'a' ''
#echo 25
#echo "$*"$* $*
#echo 26
#a "$*"$* $*
#echo 27
#IFS=' '; echo "$*"$* $*; a "$*"$* $*;unset IFS
#echo 28
#IFS=:; echo "$*"$* $*; a "$*"$* $*;unset IFS
#echo 29
#IFS=$'\\'; echo "$*"$* $*; a "$*"$* $*;unset IFS
#echo 29.1
#IFS=; echo "$*"$* $*; a "$*"$* $*;unset IFS
#echo 30
#a $*
#echo 31
#a "$*"
#echo 32
#IFS=:; a $*;unset IFS
#echo 33
#IFS=:; a "$*";unset IFS
#echo 34
#set -- '' '' ''
#a "$@"
#echo 34.1
#a $@
#echo 34.2
#a "$*"
#echo 34.3
#a $*
#echo 35
#IFS=':'; a "$@";unset IFS
#echo 36
#IFS=' '; a "$@";unset IFS
#echo 37
#IFS=':'; a $@;unset IFS
#echo 38
#IFS=' '; a $@;unset IFS
#echo 39
#IFS=':'; a "$*";unset IFS
#echo 40
#IFS=' '; a "$*";unset IFS
#echo 41
#IFS=':'; a $*;unset IFS
#echo 42
#IFS=' '; a $*;unset IFS
#echo 43
#set -- '' 'a' ''
#a "$@"
#echo 43.1
#a $@
#echo 43.2
#a "$*"
#echo 43.3
#a $*
#echo 44
#IFS=':'; a "$@";unset IFS
#echo 45
#IFS=' '; a "$@";unset IFS
#echo 46
#IFS=':'; a $@;unset IFS
#echo 47
#IFS=' '; a $@;unset IFS
#echo 48
#IFS=':'; a "$*";unset IFS
#echo 49
#IFS=' '; a "$*";unset IFS
#echo 50
#IFS=':'; a $*;unset IFS
#echo 51
#IFS=' '; a $*;unset IFS
#echo 52
#set -- a b ''
#a "$@"
#echo 52.1
#a $@
#echo 52.2
#a "$*"
#echo 52.3
#a $*
#echo 53
#IFS=':'; a "$@";unset IFS
#echo 54
#IFS=' '; a "$@";unset IFS
#echo 55
#IFS=':'; a $@;unset IFS
#echo 56
#IFS=' '; a $@;unset IFS
#echo 57
#IFS=':'; a "$*";unset IFS
#echo 58
#IFS=' '; a "$*";unset IFS
#echo 59
#IFS=':'; a $*;unset IFS
#echo 60
#IFS=' '; a $*;unset IFS
#echo 61
#set -- a 'b c ' d
#a "$@"
#echo 61.1
#a $@
#echo 61.2
#a "$*"
#echo 61.3
#a $*
#echo 62
#IFS=':'; a "$@";unset IFS
#echo 63
#IFS=' '; a "$@";unset IFS
#echo 64
#IFS=':'; a $@;unset IFS
#echo 65
#IFS=' '; a $@;unset IFS
#echo 66
#IFS=':'; a "$*";unset IFS
#echo 67
#IFS=' '; a "$*";unset IFS
#echo 68
#IFS=':'; a $*;unset IFS
#echo 69
#IFS=' '; a $*;unset IFS
#echo 70
#set -- ' a' b 'c '
#a "$@"
#echo 70.1
#a $@
#echo 70.2
#a "$*"
#echo 70.3
#a $*
#echo 71
#IFS=':'; a "$@";unset IFS
#echo 72
#IFS=' '; a "$@";unset IFS
#echo 73
#IFS=':'; a $@;unset IFS
#echo 74
#IFS=' '; a $@;unset IFS
#echo 75
#IFS=':'; a "$*";unset IFS
#echo 76
#IFS=' '; a "$*";unset IFS
#echo 77
#IFS=':'; a $*;unset IFS
#echo 78
#IFS=' '; a $*;unset IFS
#echo 79
#set -- ' a' b '  ' 'd '
#a "$@"
#echo 79.1
#a $@
#echo 79.2
#a "$*"
#echo 79.3
#a $*
#echo 80
#IFS=':'; a "$@";unset IFS
#echo 81
#IFS=' '; a "$@";unset IFS
#echo 82
#IFS=':'; a $@;unset IFS
#echo 83
#IFS=' '; a $@;unset IFS
#echo 84
#IFS=':'; a "$*";unset IFS
#echo 85
#IFS=' '; a "$*";unset IFS
#echo 86
#IFS=':'; a $*;unset IFS
#echo 87
#IFS=' '; a $*;unset IFS
#echo 88
#set -- '' 'a' '' '' 'a' '' ''
#echo 89
#echo "$*"$* $*
#echo 90
#a "$*"$* $*
#echo 91
#IFS=' '; echo "$*"$* $*; a "$*"$* $*;unset IFS
#echo 92
#IFS=:; echo "$*"$* $*; a "$*"$* $*;unset IFS
#echo 93
#IFS=$'\\'; echo "$*"$* $*; a "$*"$* $*;unset IFS
#echo 93.1
#IFS=; echo "$*"$* $*; a "$*"$* $*;unset IFS
#echo 94
#a $*
#echo 95
#a "$*"
#echo 96
#a $@
#echo 97
#a "$@"
#echo 98
#IFS=:; a $*;unset IFS
#echo 99
#IFS=:; a "$*";unset IFS
#echo 100
#}}}
	<< '__EOT' ${MAILX} ${ARGS} > ./tifs-split-xxx 2>${E0}
commandali a call a
commandali b call b
define b {
	ec "b=$# 1<$1> 2<$2> 3<$3> 4<$4> 5<$5> 6<$6> 7<$7> 8<$8> 9<$9> 10<$10> 11<$11> 12<$12> 13<$13> 14<$14> 15<$15> 16<$16> 17<$17> 18<$18> 19<$19>"
}
define a {
	ec $#,1="$1"/$1,2="$2"/$2,3="$3"/$3,4="$4"/$4,5="$5"/$5,6="$6"/$6,'*'="$*"/$*,'@'="$@"/$@,
	ec =1
	b $#,1="$1"/$1,2="$2"/$2,3="$3"/$3,4="$4"/$4,5="$5"/$5,6="$6"/$6,'*'="$*"/$*,'@'="$@"/$@,
	ec =2
	ec $#,1= "$1" , $1 , 2= "$2" , $2 , 3= "$3" , $3 , 4= "$4" , $4 , 5= "$5" , $5 , 6= "$6" , $6 , '*=' "$*" , $* , '@=' "$@" , $@ ,
	ec =3
	b $#,1= "$1" , $1 , 2= "$2" , $2 , 3= "$3" , $3 , 4= "$4" , $4 , 5= "$5" , $5 , 6= "$6" , $6 , '*=' "$*" , $* , '@=' "$@" , $@ ,
}
ec 1
ec "$*"$* $*
ec 2
a "$*"$* $*
ec 3
se ifs=:; ec "$*"$* $*; a "$*"$* $*; uns ifs
ec 4
vpospar set a '' b c
ec "$*"$* $*
ec 5
a "$*"$* $*
ec 6
se ifs=': '; ec "$*"$* $*; a "$*"$* $*; uns ifs
ec 7
se ifs=' :'; ec "$*"$* $*; a "$*"$* $*; uns ifs
ec 8
ec "$*"$* $*; a "$*"$* $*; uns ifs
ec 9
se ifs=; ec "$*"$* $*; a "$*"$* $*; uns ifs
ec 10
se ifs= ; ec "$*"$* $*; a "$*"$* $*; uns ifs
ec 11
se ifs=$'\t'; ec "$*"$* $*; a "$*"$* $*; uns ifs
ec 12
se ifs=$'\n'; ec "$*"$* $*; a "$*"$* $*; uns ifs
ec 13
se ifs=$'\\'; ec "$*"$* $*; a "$*"$* $*; uns ifs
ec 13.1
se ifs=; ec "$*"$* $*; a "$*"$* $*; uns ifs
ec 14
vpospar set '' '' ''
ec 15
ec "$*"$* $*
ec 16
a "$*"$* $*
ec 17
se ifs=' '; ec "$*"$* $*; a "$*"$* $*; uns ifs
ec 18
se ifs=:; ec "$*"$* $*; a "$*"$* $*; uns ifs
ec 19
se ifs=$'\\'; ec "$*"$* $*; a "$*"$* $*; uns ifs
ec 19.1
se ifs=; ec "$*"$* $*; a "$*"$* $*; uns ifs
ec 20
a $*
ec 21
a "$*"
ec 22
se ifs=:; a $*; uns ifs
ec 23
se ifs=:; a "$*"; uns ifs
ec 24
vpospar set '' 'a' ''
ec 25
ec "$*"$* $*
ec 26
a "$*"$* $*
ec 27
se ifs=' '; ec "$*"$* $*; a "$*"$* $*; uns ifs
ec 28
se ifs=:; ec "$*"$* $*; a "$*"$* $*; uns ifs
ec 29
se ifs=$'\\'; ec "$*"$* $*; a "$*"$* $*; uns ifs
ec 29.1
se ifs=; ec "$*"$* $*; a "$*"$* $*; uns ifs
ec 30
a $*
ec 31
a "$*"
ec 32
se ifs=:; a $*; uns ifs
ec 33
se ifs=:; a "$*"; uns ifs
ec 34
vpospar set '' '' ''
a "$@"
ec 34.1
a $@
ec 34.2
a "$*"
ec 34.3
a $*
ec 35
se ifs=':'; a "$@"; uns ifs
ec 36
se ifs=' '; a "$@"; uns ifs
ec 37
se ifs=':'; a $@; uns ifs
ec 38
se ifs=' '; a $@; uns ifs
ec 39
se ifs=':'; a "$*"; uns ifs
ec 40
se ifs=' '; a "$*"; uns ifs
ec 41
se ifs=':'; a $*; uns ifs
ec 42
se ifs=' '; a $*; uns ifs
ec 43
vpospar set '' 'a' ''
a "$@"
ec 43.1
a $@
ec 43.2
a "$*"
ec 43.3
a $*
ec 44
se ifs=':'; a "$@"; uns ifs
ec 45
se ifs=' '; a "$@"; uns ifs
ec 46
se ifs=':'; a $@; uns ifs
ec 47
se ifs=' '; a $@; uns ifs
ec 48
se ifs=':'; a "$*"; uns ifs
ec 49
se ifs=' '; a "$*"; uns ifs
ec 50
se ifs=':'; a $*; uns ifs
ec 51
se ifs=' '; a $*; uns ifs
ec 52
vpospar set a b ''
a "$@"
ec 52.1
a $@
ec 52.2
a "$*"
ec 52.3
a $*
ec 53
se ifs=':'; a "$@"; uns ifs
ec 54
se ifs=' '; a "$@"; uns ifs
ec 55
se ifs=':'; a $@; uns ifs
ec 56
se ifs=' '; a $@; uns ifs
ec 57
se ifs=':'; a "$*"; uns ifs
ec 58
se ifs=' '; a "$*"; uns ifs
ec 59
se ifs=':'; a $*; uns ifs
ec 60
se ifs=' '; a $*; uns ifs
ec 61
vpospar set a 'b c ' d
a "$@"
ec 61.1
a $@
ec 61.2
a "$*"
ec 61.3
a $*
ec 62
se ifs=':'; a "$@"; uns ifs
ec 63
se ifs=' '; a "$@"; uns ifs
ec 64
se ifs=':'; a $@; uns ifs
ec 65
se ifs=' '; a $@; uns ifs
ec 66
se ifs=':'; a "$*"; uns ifs
ec 67
se ifs=' '; a "$*"; uns ifs
ec 68
se ifs=':'; a $*; uns ifs
ec 69
se ifs=' '; a $*; uns ifs
ec 70
vpospar set ' a' b 'c '
a "$@"
ec 70.1
a $@
ec 70.2
a "$*"
ec 70.3
a $*
ec 71
se ifs=':'; a "$@"; uns ifs
ec 72
se ifs=' '; a "$@"; uns ifs
ec 73
se ifs=':'; a $@; uns ifs
ec 74
se ifs=' '; a $@; uns ifs
ec 75
se ifs=':'; a "$*"; uns ifs
ec 76
se ifs=' '; a "$*"; uns ifs
ec 77
se ifs=':'; a $*; uns ifs
ec 78
se ifs=' '; a $*; uns ifs
ec 79
vpospar set ' a' b '  ' 'd '
a "$@"
ec 79.1
a $@
ec 79.2
a "$*"
ec 79.3
a $*
ec 80
se ifs=':'; a "$@"; uns ifs
ec 81
se ifs=' '; a "$@"; uns ifs
ec 82
se ifs=':'; a $@; uns ifs
ec 83
se ifs=' '; a $@; uns ifs
ec 84
se ifs=':'; a "$*"; uns ifs
ec 85
se ifs=' '; a "$*"; uns ifs
ec 86
se ifs=':'; a $*; uns ifs
ec 87
se ifs=' '; a $*; uns ifs
ec 88
vpospar set '' 'a' '' '' 'a' '' ''
ec 89
ec "$*"$* $*
ec 90
a "$*"$* $*
ec 91
se ifs=' '; ec "$*"$* $*; a "$*"$* $*; uns ifs
ec 92
se ifs=:; ec "$*"$* $*; a "$*"$* $*; uns ifs
ec 93
se ifs=$'\\'; ec "$*"$* $*; a "$*"$* $*; uns ifs
ec 93.1
se ifs=; ec "$*"$* $*; a "$*"$* $*; uns ifs
ec 94
a $*
ec 95
a "$*"
ec 96
a $@
ec 97
a "$@"
ec 98
se ifs=:; a $*; uns ifs
ec 99
set ifs=:; a "$*"; uns ifs
ec 100
__EOT
#	#}}}
	cke0 ifs-split-xxx 0 ./tifs-split-xxx '2247120891 50484'

	# identical to t_call_xcall:ifs-posix-split, but *with* pospar (=X= part differs) {{{
# proof ({{{
#a() {
#	b() { echo "b=$# 1<$1> 2<$2> 3<$3> 4<$4> 5<$5>"; }
#	set -- "$@"
#	echo $#
#	echo ,$1,$2,$3,$4,$5,; b ,$1,$2,$3,$4,$5,
#}
#set -- a b: c
#echo =1=
#a $*
#echo =2=
#IFS='=: '; a $*; unset IFS
##
#set -- a: b: c:
#echo =3=
#a $*
#echo =4=
#IFS='=: '; a $*; unset IFS
#}}}
	<< '__EOT' ${MAILX} ${ARGS} > ./tifs-posix-split 2>${E0}
commandali b call b
define b {
	ec "b=$# 1<$1> 2<$2> 3<$3> 4<$4> 5<$5>"
}
define a {
	vpospar se "$@"
	ec $#
	ec ,$1,$2,$3,$4,$5,; b ,$1,$2,$3,$4,$5,
}
vpospar se a b: c
ec =1=
call a $*
ec =2=
se ifs='=: '; call a $*; uns ifs
#
vpospar se a: b: c:
ec =3=
call a $*
ec =4=
se ifs'=: '; call a $*; uns ifs
#
se posix
vpospar se a b: c
ec =5=
call a $*
ec =6=
se ifs='=: '; call a $*; uns ifs
#
vpospar se a: b: c:
ec =7=
call a $*
ec =8=
se ifs'=: '; call a $*; uns ifs
#
ec =X=
uns posix
vpospar se a= a; ec $#,$1,$2,$3,; se ifs=':= '; vpospar se $*; ec $#,$1,$2,$3,; uns ifs
vpospar se a= a; ec $#,$1,$2,$3,; se ifs=':= ' posix; vpospar se $*; ec $#,$1,$2,$3,; uns ifs posix
__EOT
	#}}}
	cke0 ifs-posix-split 0 ./tifs-posix-split '1453381618 446'

	#{{{
	<< '__EOT' ${MAILX} ${ARGS} > ./t1 2>${E0}
commandali x ec '"$?/$^ERRNAME/$#: $* / $@ / <$1><$2><$3><$4>"'
commandali y ec '"infun:$?/$^ERRNAME/$#:$*/$@/<$1><$2><$3><$4>"'
vpospar se hey, "'you    ", world!
x
>x vpo quote; ec "x<$x>"
vpo clear;x
>y vpo quote;ec "y<$y>"
eval vposp se "${x}";x
eval vpos se "${y}";x
eval vp s "${x}";x
define infun2 {
	ec "infun2:$?/$^ERRNAME/$#:$*/$@/<$1><$2><$3><$4>"
	>z vpo quote;ec "infun2:z<$z>"
}
define infun {
	y
	>y vpo q;ec "infun:y<$y>"
	eval vpo s "${x}";y
	vpo c;y
	eval call infun2 "$x"
	y
	eval vpo set "${y}";y
}
call infun This "in a" fun
x
vpo clear;x
__EOT
	#}}}
	cke0 1 0 ./t1 '155175639 866'

	#{{{
# proof ({{{
#set -e
#(shopt -s expand_aliases) >/dev/null 2>&1 && shopt -s expand_aliases
#alias x='echo "$#: $* / $@ / <$1><$2><$3><$4>"'
#
#IFS=\';set -- hey, "'you    ", world!;unset IFS;x
#IFS==;x="${@@Q}";unset IFS;echo "x<$x>"
##
#set --;x
#set -- $x;x
#set --;x
#eval set -- "$x";x
##
#set --;x
#IFS==;set -- $x;unset IFS;x
#set --;x
#IFS==;eval set -- "$x";unset IFS;x
#
#IFS=,;set -- hey, "'you    ", world!;unset IFS;x
#x="${@@Q}";echo "x<$x>"
##
#set --;x
#set -- $x;x
#set --;x
#eval set -- "$x";x
##
#set --;x
#IFS=,;set -- $x;unset IFS;x
#set --;x
#IFS=,;eval set -- "$x";unset IFS;x
#
#IFS=$',\t';set -- hey, "'you    ", world!;unset IFS;x
#x="${@@Q}";echo "x<$x>"
##
#set --;x
#set -- $x;x
#set --;x
#eval set -- "$x";x
##
#set --;x
#IFS=$',\t';set -- $x;unset IFS;x
#set --;x
#}}}
	<< '__EOT' ${MAILX} ${ARGS} > ./tifs 2>${E0}
commandali x ec '"$#: $* / $@ / <$1><$2><$3><$4>"'

se ifs=\';vpo se hey, "'you    ", world!;uns ifs;x
se ifs==;>x vpo quote;uns ifs;ec "x<$x>"
#
vpo clear;x
vpo se ${x};x
vpo clear;x
eval vpo se "${x}";x
#
vpo clear;x
se ifs==;vpo se ${x};uns ifs;x
vpo clear;x
se ifs==;eval vpo se "${x}";uns ifs;x

se ifs=,;vpo se hey, "'you    ", world!;uns ifs;x
>x vpo quote;ec "x<$x>"
#
vpo clear;x
vpo se ${x};x
vpo clear;x
eval vpo se "${x}";x
#
vpo clear;x
se ifs=,;vpo se ${x};uns ifs;x
vpo clear;x
se ifs=,;eval vpo se "${x}";uns ifs;x

se ifs=$',\t';vpo se hey, "'you    ", world!;uns ifs;x
>x vpo quote;ec "x<$x>"
#
vpo clear;x
vpo se ${x};x
vpo clear;x
eval vpo se "${x}";x
#
vpo clear;x
se ifs=$',\t';vpo se ${x};uns ifs;x
vpo clear;x
se ifs=$',\t';eval vpo se "${x}";uns ifs;x
__EOT
	#}}}
	cke0 ifs 0 ./tifs '2945892861 1536'

	#{{{
# proof {{{
#set -e
#(shopt -s expand_aliases) >/dev/null 2>&1 && shopt -s expand_aliases
#alias x='echo ",#=$#,*=$*,1=$1,2=$2,3=$3,4=$4,5=$5,6=$6,"'
#i=' :: :: : '
#echo =-1=
#set -- $
#x
#set -- $ i
#x
#echo =0=
#set -- $i
#x
#eval set -- $i
#x
#set -- :: :: : 
#x
#echo =1=
#IFS=:; set -- $i; unset IFS
#x
#IFS=:; eval set -- "$i"; unset IFS
#x
#IFS=:; set -- :: :: : ; unset IFS
#x
#echo =2=
#IFS=:\ ; set -- $i; unset IFS
#x
#IFS=:\ ; eval set -- "$i"; unset IFS
#x
#IFS=:\ ; set -- :: :: : ; unset IFS
#x
#}}}
	<< '__EOT' ${MAILX} ${ARGS} > ./tifs-types-split-2 2>${E0}
commandalias ca \\commandalias
ca x ec '",#=$#,*=$*,1=$1,2=$2,3=$3,4=$4,5=$5,6=$6,"'
ca y ec '",#=$^#,*=$^*,1=$^1,2=$^2,3=$^3,4=$^4,5=$^5,6=$^6,"'
se i=' :: :: : '
ec =-1=
vpo se $
x
vpo se $ i
x
ec =0=
vpo se $i
x
eval vpo set $i
x
vpo set :: :: : 
x
ec =1=
se ifs=:; vpo set $i; uns ifs
x
se ifs=:; eval vpo set "$i"; uns ifs
x
se ifs=:; vpo set :: :: : ; uns ifs
x
ec =2=
se ifs=:\ ; vpo se $i; uns ifs
x
se ifs=:\ ; eval vpo se "$i"; uns ifs
x
se ifs=:\ ; vpo se :: :: : ; uns ifs
x
ec =-1=
vpo ^ se $
y
vpo ^ se $ i
y
ec =0=
vpo ^ se $i
y
eval vpo ^ se "$i"
y
vpo ^ se :: :: : 
y
ec =1=
se ifs=:; vpo ^ se $i; uns ifs
y
se ifs=:; eval vpo ^ se "$i"; uns ifs
y
se ifs=:; vpo ^ se :: :: : ; uns ifs
y
ec =2=
se ifs=:\ ; vpo ^ se $i; uns ifs
y
se ifs=:\ ; eval vpo ^ se "$i"; uns ifs
y
se ifs=:\ ; vpo ^ se :: :: : ; uns ifs
y
__EOT
	#}}}
	cke0 ifs-types-split-2 0 ./tifs-types-split-2 '552136220 844'

	#{{{
# proof ({{{
#set -e
#(shopt -s expand_aliases) >/dev/null 2>&1 && shopt -s expand_aliases
#alias x='echo "$#: <$1><$2><$3>"'
#
#e=e x=$'a b\n#c d\n: $e f\n'
#
#echo =1=
#IFS=$'\n'; set -- "$x"; unset IFS; x
#echo =2=
#set -- "$x"; x
#echo =3=
#IFS=$'\n'; eval set -- "$x"; unset IFS; x
#}}}
	<< '__EOT' ${MAILX} ${ARGS} > ./tevalset 2>${E0}
commandali x ec '"$#: <$1><$2><$3>"'
se e=e x=$'a b\n#c d\n: $e f\n'

ec =1=
se ifs=$'\n'; vpospar se "$x"; uns ifs; x
ec =2=
vpospar se "$x"; x
ec =3=
se ifs=$'\n'; eval vpospar se "$x"; uns ifs; x
ec =4=
se ifs=$'\n'; vpospar evalse "$x"; uns ifs; x
ec =5=
vpospar evalse "$x"; x "<$4><$5><$6><$7>"
ec =6=
vpospar evalse ''; x
ec =7=
vpospar evalse 'a b c'; x
__EOT
	#}}}
	cke0 evalset 0 ./tevalset '1073138811 166'

	#{{{
	</dev/null ${MAILX} ${ARGS} -X '
commandalias x echo '"'"'$?: $#: <$1><$2><$3><$4> x<$x>'"'"'
define t1 {
	x
	global vpospar set a1 b1 c1 d1
	x
}
define t2 {
	x
	local >x global vpospar quote
	x
	ec "x <$x>"
	local >x vpospar quote
	x
	ec "x <$x>"
}
x
vpospar set a b c d
x
call t1 t1.1 t1.2 t1.3 t1.4
x
call t2 t2.1 t2.2 t2.3 t2.4
x
local call t2 t3.1 t3.2 t3.3 t3.4
x' \
	> ./tglobal 2>${E0}
	#}}}
	cke0 global 0 ./tglobal '2494928013 543'

	#{{{
	</dev/null ${MAILX} ${ARGS} -X '
define hi {
	local pp our >i$((i = 1 + 1)) global vpospar quote
	xcall t "$@"
}
define t {
	ec "args<$*> i2<$i2> i<$i>"
}
vpospar se three four
call hi one two
var i2 i' \
	> ./tmulsco 2>${E0}
	#}}}
	cke0 mulsco 0 ./tmulsco '1683530866 54'

	#{{{
	</dev/null ${MAILX} ${ARGS} -X '
define hi {
	local pp our >i$((i = 1 + 1)) global vpospar ^ quote
	xcall t "$@"
}
define t {
	ec "args<$*> i2<$i2> i<$i>"
}
vpospar ^ se three four
call hi one two
var i2 i
shift ^ -1
call hi one two
var i2 i' \
	> ./trsetmulsco 2>${E0}
	#}}}
	cke0 rsetmulsco 0 ./trsetmulsco '3750188388 103'

	t_epilog "${@}"
} #}}}

t_atxplode() { #{{{
	t_prolog "${@}"

#	# disproofer (needs bash or so)
#	#{{{
#	${cat} > ./t.sh << '_EOT'
#x() { echo $#; }
#xxx() {
#	printf " (1/$#: <$1>)"
#	shift
#	if [ $# -gt 0 ]; then
#		xxx "$@"
#	else
#		echo
#	fi
#}
#yyy() {
#	eval "$@ ' ball"
#}
#set --
#x "$@"
#x "$@"''
#x " $@"
#x "$@ "
#printf yyy;yyy 'xxx' "b\$'\t'u ' "
#printf xxx;xxx arg ,b		u.
#printf xxx;xxx arg ,  .
#printf xxx;xxx arg ,ball.
#_EOT
#	#}}}
#	${SHELL} ./t.sh > ./t1disproof 2>${E0}
#	cke0 1disproof 0 ./t1disproof '41566293 164'

	#{{{
	<< '_EOT' ${MAILX} ${ARGS} > ./t1 2>${E0}
define x {
	echo $#
}
define xxx {
	echon " (1/$#: <$1>)"
	shift
	if $# -gt 0; \xcall xxx "$@"; end
	ec
}
define yyy {
	eval "$@ ' ball"
}
vpospar set
call x "$@"
call x "$@"''
call x " $@"
call x "$@ "
echon yyy;call yyy '\call xxx' "b\$'\t'u ' "
echon xxx;call xxx arg ,b		 u.
echon xxx;call xxx arg ,  .
echon xxx;call xxx arg ,ball.
_EOT
	#}}}
	cke0 1 0 ./t1 '41566293 164'

	# same but notation
	#{{{
	<< '_EOT' ${MAILX} ${ARGS} > ./t2 2>${E0}
define x {
	echo ${#}
}
define xxx {
	echon " (1/${#}: <${1}>)"
	shift
	if ${#} -gt 0; \xcall xxx "${@}"; end
	ec
}
define yyy {
	eval "${@} ' ball"
}
vpospar set
call x "${@}"
call x "${@}"''
call x " ${@}"
call x "${@} "
echon yyy;call yyy '\call xxx' "b\$'\t'u ' "
echon xxx;call xxx arg ,b		 u.
echon xxx;call xxx arg ,  .
echon xxx;call xxx arg ,ball.
_EOT
	#}}}
	cke0 2 0 ./t2 '41566293 164'

#	# disproofer
#	#{{{
#c() { echo "$# 1<$1> 2<$2> 3<$3> *<$*> @<$@>"; }
#set -- a\ b c\ d e\ f
#echo 1
#c $*
#c $@
#c "$*"
#c "$@"
#echo 2
#IFS=:
#c $*
#c $@
#c "${*}"
#c "${@}"
#echo 3
#IFS=
#c $*
#c $@
#c "$*"
#c "$@"
#echo 4
#unset IFS
#set --
#c $*
#c $@
#c "$*"
#c "$@"
#	#}}}
	#{{{
	</dev/null ${MAILX} ${ARGS} -X '
define c {
	ec "$# 1<$1> 2<$2> 3<$3> *<$*> @<$@>"
}
vpospar se a\ b c\ d e\ f
ec 1
call c $*
call c $@
call c "$*"
call c "$@"
ec 2
se ifs=:
call c $*
call c $@
call c "${*}"
call c "${@}"
ec 3
se ifs=
call c $*
call c $@
call c "$*"
call c "$@"
ec 4
uns ifs
vpospar se
call c $*
call c $@
call c "$*"
call c "$@"' \
	> ./t3 2>${E0}
	#}}}
	cke0 3 0 ./t3 '4274322865 714'

	# Dup 3 in meaning for ^.. result sets, ++ {{{
	</dev/null ${MAILX} ${ARGS} -X '
define c {
	ec "$# 1<$1> 2<$2> 3<$3> *<$*> @<$@>"
}
vpospar ^ se a\ b c\ d e\ f
ec "0 is <$^0>"
ec 1
call c $^*
call c $^@
call c "$^*"
call c "$^@"
ec 2
se ifs=:
call c $^*
call c $^@
call c "${^*}"
call c "${^@}"
ec 3
se ifs=
call c $^*
call c $^@
call c "$^*"
call c "$^@"
ec 3.5
shift ^
ec "0 is <$^0>"
call c $^*
call c $^@
call c "$^*"
call c "$^@"
ec 4
uns ifs
vpospar ^ se
ec "0 is <$^0>"
call c $^*
call c $^@
call c "$^*"
call c "$^@"' \
	> ./t4 2>${E0}
	#}}}
	cke0 4 0 ./t4 '1256650710 905'

	t_epilog "${@}"
} #}}}

t_read() { #{{{
	t_prolog "${@}"

	#{{{
	${cat} << '__EOT' > ./t1in
   hey1, "'you    ", world!
   hey2, "'you    ", bugs bunny!
   hey3, "'you    ",     
   hey4, "'you    "
__EOT
	<< '__EOT' ${MAILX} ${ARGS} -X'readctl create ./t1in' > ./t1 2>${E0}
commandalias x echo '"$?/$^ERRNAME / <$a><$b><$c>"'
read a b c;x
read a b c;x
read a b c;x
read a b c;x
unset a b c;read a b c;x
readctl remove ./t1in;ec "readctl remove:$?/$^ERRNAME"
__EOT
	#}}}
	cke0 1 0 ./t1 '1527910147 173'

	#{{{
	${cat} << '__EOT' > ./tifsin
   hey2.0,:"'you    ",:world!:mars.:
   hey2.1,:"'you    ",:world!
   hey2.2,:"'you    ",:bugs bunny!
   hey2.3,:"'you    ",:    
   hey2.4,:"'you    ":
   :
__EOT
	<< '__EOT' 6< ./tifsin ${MAILX} ${ARGS} -X 'readctl create 6' > ./tifs 2>${E0}
commandalias x ec '"$?/$^ERRNAME / <$a><$b><$c>"'
se ifs=:
read a b c;x
read a b c;x
read a b c;x
read a b c;x
read a b c;x
read a b c;x
uns a b c;read a b c;x
read a b c;x
readctl r 6;ec "readctl remove:$?/$^ERRNAME"
__EOT
	#}}}
	cke0 ifs 0 ./tifs '890153490 298'

	#{{{
	{
		echo 'hey1.0,:'"'"'you    ",:world!:mars.	'
		echo 'hey2.0,:'"'"'you    ",:world!:mars.:	'
		echo 'hey3.0,:'"'"'you    ",:world!:mars.::	'
	} > ./tifsin-2
	</dev/null ${MAILX} ${ARGS} -X '
commandalias r read
commandalias y ec \"<\$a><\$b><\$c><\$d><\$e>\"
define x {
	local se v=$*
	readctl c ./tifsin-2
	se ifs=":	";eval r "$v";uns ifs;y
	se ifs=":	";eval r "$v";uns ifs;y
	se ifs=":	";eval r "$v";uns ifs;y
	readctl r ./tifsin-2; readctl c ./tifsin-2
	set ifs=:;eval r "$v";uns ifs;y
	set ifs=:;eval r "$v";uns ifs;y
	set ifs=:;eval r "$v";uns ifs;y
	readctl r ./tifsin-2; ec
}
call x a
call x a b
call x a b c
call x a b c d
call x a b c d e
' \
	> ./tifs-2 2>${E0}
	#}}}
	cke0 ifs-2 0 ./tifs-2 '730636002 1250'

	#{{{
	${cat} << '__EOT' > ./tifs-3-in
		   #212		 $SHELL du		
		   212		 #$SHELL du		
		   212		 $SHELL #du		

__EOT
	<< '__EOT' ${MAILX} ${ARGS} -X'readctl c ./tifs-3-in' > ./tifs-3 2>${E0}
commandalias x ec '"$?/$^ERRNAME / <$a><$b><$c>"'
read a;x
read a b;x
read a b c;x
readctl r ./tifs-3-in;ec "readctl remove:$?/$^ERRNAME"
__EOT
	#}}}
	cke0 ifs-3 0 ./tifs-3 '316016421 114'

	#{{{
	${cat} << '__EOT' > ./tifs-4-in
a:b:c
 : :
: : 
::
__EOT
	<< '__EOT' ${MAILX} ${ARGS} > ./tifs-4 2>${E0}
commandalias x ec '"$x/$y / <$a><$b><$c>"'
readctl c ./tifs-4-in
define t {
	se ifs=:; read a b c; local se x=$? y=$^ERRNAME; x; uns ifs
	if $x -ge 0; xcall t; en
}
call t
readctl r ./tifs-4-in;ec "readctl remove:$?/$^ERRNAME"

commandalias x ec '"$x/$y / ^#=$^# ^0=$^0 ^1<$^1> ^2<$^2> ^3<$^3> ^*<$^*>"'
readctl c ./tifs-4-in
define t {
	se ifs=:; read ^; local se x=$? y=$^ERRNAME; x; uns ifs
	if $x -ge 0; xcall t; en
}
call t
readctl r ./tifs-4-in;ec "readctl remove:$?/$^ERRNAME"
__EOT
	#}}}
	cke0 ifs-4 0 ./tifs-4 '2749867790 347'

	#{{{
	<< '__EOT' ${MAILX} ${ARGS} > ./treadall 2>${E0}
commandalias x ec '"$?/$^ERRNAME / <$d>"'
readctl create ./t1in
readall d;x
set d;readall d;x
readctl create tifsin
readall d;x
set d;readall d;x
readctl remove ./t1in;ec "$?/$^ERRNAME";\
	readctl remove tifsin;ec "$?/$^ERRNAME"
echo '### now with empty lines'
! printf 'one line\n\ntwo line\n\n' > ./temptynl
readctl create ./temptynl;ec "$?/$^ERRNAME"
readall d;x
readctl remove ./temptynl;ec "$?/$^ERRNAME"
__EOT
	#}}}
	cke0 readall 0 ./treadall '4113506527 405'

	#{{{
	{
		echo abra
		echo kadabra
	} > ./tlocalin
	</dev/null ${MAILX} ${ARGS} -X '
commandalias x ec \"\$?/\$^ERRNAME\"
define x {
	echo "==$1"
	readctl creat ./tlocalin;x
	eval local "$1" locvar;x;ec "L<$locvar>"
	readctl remo ./tlocalin;x
}
define x2 {
	echo "==$1/$locvar"
	readctl creat ./tlocalin;x
	eval local "$1" locvar;x;ec "L<$locvar>"
	xcall y2 "$1"
}
define y2 {
	echo "===$1/$locvar"
	eval local "$1" locvar;x;ec "L<$locvar>"
	readctl remo ./tlocalin;x
}
set locvar=run
call x read;echo "G<$locvar>"
call x readall;echo "G<$locvar>"
call x2 read;echo "G<$locvar>"
call x2 readall;echo "G<$locvar>"
' \
	> ./tlocal 2>${E0}
	#}}}
	cke0 local 0 ./tlocal '140963573 266'

	#{{{
	{
		echo abra
		echo kadabra
	} > ./tourin
	</dev/null ${MAILX} ${ARGS} -X '
commandalias x echo \"\$?/\$^ERRNAME\"
define x {
	echo "==$1"
	readctl creat ./tourin;x
	eval our "$1" ourvar;x;ec "L<$ourvar>"
	readctl remo ./tourin;x
}
define x2 {
	echo "==$1/$ourvar"
	readctl creat ./tourin;x
	eval our "$1" ourvar;x;ec "L<$ourvar>"
	xcall y2 "$1"
}
define y2 {
	echo "===$1/$ourvar"
	eval our "$1" ourvar;x;ec "L<$ourvar>"
	readctl remo ./tourin;x
}
set ourvar=run
call x read;ec "G<$ourvar>"
call x readall;ec "G<$ourvar>"
call x2 read;ec "G<$ourvar>"
call x2 readall;ec "G<$ourvar>"
' \
	> ./tour 2>${E0}
	#}}}
	cke0 our 0 ./tour '4284478842 287'

	#{{{
	${cat} << '__EOT' > ./tresult-set-in
one
1 2
1 2 '3 3.5'

1 2 '3 3.5' 4
1 2 '3 3.5' 4 5
__EOT
	<< '__EOT' ${MAILX} ${ARGS} -X'readctl c ./tresult-set-in' > ./tresult-set 2>${E0}
commandalias x ec '"$x/$y / ^#=$^# ^0=$^0 ^1<$^1> ^3<$^3> ^*<$^*>"'
define t {
	read ^;local se x=$? y=$^ERRNAME;x
	if $x -ge 0; xcall t; en
}
call t
readctl r ./tresult-set-in;ec "readctl remove:$?/$^ERRNAME"
__EOT
	#}}}
	cke0 result-set 0 ./tresult-set '3320907390 324'

	t_epilog "${@}"
} #}}}

t_readsh() { #{{{
	t_prolog "${@}"

	#{{{
	${cat} << '__EOT' > ./t1in
   from@exam.ple	   ' diet spliced <from@exam.ple>   '	   'a' 
   from@exam.ple ' diet spliced <from@exam.ple>   ' 'a'	 
   from@exam.ple ' diet spliced <from@exam.ple>   ''a'  
   from@exam.ple' diet spliced <from@exam.ple>   ''a'  
__EOT
	<< '__EOT' ${MAILX} ${ARGS} -X'readctl c ./t1in' > ./t1 2>${E0}
commandalias x ec '"$?/$^ERRNAME / <$a><$b><$c>"'
readsh a b c;x
readsh a b c;x
readsh a b c;x
readsh a b c;x
uns a b c;read a b c;x
readctl r ./t1in;echo "readctl remove:$?/$^ERRNAME"
__EOT
	#}}}
	cke0 1 0 ./t1 '2955084684 291'

	#{{{
	${cat} << '__EOT' > ./t2in
		   #212'	'	 $SHELL du		
		   212		 #$SHELL du		
		   212	'	 '$SHELL #du		

__EOT
	<< '__EOT' ${MAILX} ${ARGS} -X'readctl c ./t2in' > ./t2 2>${E0}
commandalias x ec '"$?/$^ERRNAME / <$a><$b><$c>"'
readsh a;x
readsh a b;x
readsh a b c;x
readctl r ./t2in;ec "readctl remove:$?/$^ERRNAME"
__EOT
	#}}}
	cke0 2 0 ./t2 '780130043 115'

	#{{{
	{
		echo abra
		echo kadabra
	} > ./tlocalin
	</dev/null ${MAILX} ${ARGS} -X '
commandalias x ec \"\$?/\$^ERRNAME\"
define x {
	readctl c ./tlocalin;x
	local readsh locvar;x;ec "L<$locvar>"
	readctl r ./tlocalin;x
}
define x2 {
	ec "==$locvar"
	readctl c ./tlocalin;x
	local readsh locvar;x;ec "L<$locvar>"
	xcall y2
}
define y2 {
	ec "===$locvar"
	local readsh locvar;x;ec "L<$locvar>"
	readctl r ./tlocalin;x
}
set locvar=run
call x;ec "G<$locvar>"
call x2;ec "G<$locvar>"
' \
	> ./tlocal 2>${E0}
	#}}}
	cke0 local 0 ./tlocal '3023528107 103'

	#{{{
	{
		echo abra
		echo kadabra
	} > ./tourin
	</dev/null ${MAILX} ${ARGS} -X '
commandalias x ec \"\$?/\$^ERRNAME\"
define x {
	readctl creat ./tourin;x
	our readsh ourvar;x;ec "L<$ourvar>"
	readctl remo ./tourin;x
}
define x2 {
	echo "==$ourvar"
	readctl creat ./tourin;x
	our readsh ourvar;x;ec "L<$ourvar>"
	xcall y2
}
define y2 {
	echo "===$ourvar"
	our readsh ourvar;x;ec "L<$ourvar>"
	readctl remo ./tourin;x
}
set ourvar=run
call x;ec "G<$ourvar>"
call x2;ec "G<$ourvar>"
' \
	> ./tour 2>${E0}
	#}}}
	cke0 our 0 ./tour '4070904975 104'

	#{{{
	${cat} << '__EOT' > ./tresult-set-in
one
1 2
1 2 '3 3.5'

1 2 '3 3.5' 4
1 2 '3 3.5' 4 5
__EOT
	<< '__EOT' ${MAILX} ${ARGS} -X'readctl c ./tresult-set-in' > ./tresult-set 2>${E0}
commandalias x ec '"$x/$y / ^#=$^# ^0=$^0 ^1<$^1> ^3<$^3> ^*<$^*>"'
define t {
	readsh ^;local se x=$? y=$^ERRNAME;x
	if $x -ge 0; xcall t; en
}
call t
readctl r ./tresult-set-in;ec "readctl remove:$?/$^ERRNAME"
__EOT
	#}}}
	cke0 result-set 0 ./tresult-set '3887266309 327'

	t_epilog "${@}"
} #}}}

t_fop() { # XXX improve writes when we have redirection {{{
	t_prolog "$@"

	if have_feat cmd-fop; then :; else
		t_echoskip '[!CMD_FOP]'
		t_epilog "$@"
		return
	fi

	# touch,stat,rm,lock,create,rewind,pass,close,remove <-> reading {{{
	<< '__EOT' $MAILX $ARGS -SCAT=$cat > ./t1 2>$E0
commandalias x ec '"$?/$^ERRNAME :$res:"'
ec ===T1
>res fop touch ./t1.1;x
uns res;>res_noecho fop stat ./t1.1;x
>res fop rm ./t1.1;x
>res fop stat ./t1.1;x
ec ===T2
>fd fop lock ./t1.2 w;x
#xxx write on our own
! (echo l1;echo l2;echo l3;) > ./t1.2
ec ===readctl create 2.1
readctl create "$fd";x
read res;x
read res;x
read res;x
read res;x
ec ===rewind 2.1.1
>xres fop rewind "$fd";x
if $xres -ne $fd;ec ERR;en
read res;x
read res;x
read res;x
read res;x
ec ===rewind 2.1.2
>xres fop rewind "$fd";x
if $xres -ne $fd;ec ERR;en
>res fop pass "$fd" @ "$CAT && exit 11";x
>res fop pass "$fd" - "$CAT && exit 12";x
ec ===rewind 2.1.3
>xres fop rewind "$fd";x
if $xres -ne $fd;ec ERR;en
>res fop pass "$fd" - "$CAT && exit 13";x
>res fop pass "$fd" - "$CAT && exit 14";x
ec ===dtors 2.1
>xres fop close "$fd";x
if $xres -ne "$fd";ec ERR;end
>res fop close "$fd";x
readctl remove "$fd";x
__EOT
	#}}}
	cke0 1 0 ./t1 '2930509783 397'

	if have_feat flock; then
		#{{{
		<< '__EOT' $MAILX $ARGS -SCAT=$cat > ./t2 2>$E0
commandalias x ec '"$?/$^ERRNAME :$res:"'
ec ===T1
>res fop flock ./t2.1 a 'echo x1;echo x2;echo x3';x
>fd fop flock ./t2.1 r;x
ec ===readctl create 1.1
readctl create "$fd";x
ec ===rewind 1.1.1
>fd fop rewind "$fd";x
read res;x
read res;x
read res;x
read res;x
ec ===rewind 1.1.2
uns res; >fd fop rewind "$fd";x
>res fop pass "$fd" @ "$CAT && exit 21";x
>res fop pass "$fd" - "$CAT && exit 22";x
ec ===rewind 1.1.3
uns res; >fd fop rewind "$fd";x
>res fop pass "$fd" - "$CAT && exit 23";x
>res fop pass "$fd" - "$CAT && exit 24";x
ec ===dtors 1.1
uns res; >fd fop close "$fd";x
>res fop close "$fd";x
readctl remove "$fd";x
__EOT
		#}}}
		cke0 2 0 ./t2 '2765344548 294'
	else
		t_echoskip '2:[!FLOCK]'
	fi

	# open,rewind,create,close,remove,pass <-> reading {{{
	<< '__EOT' $MAILX $ARGS -SCAT=$cat > ./t3 2>$E0
commandalias x ec '"$?/$^ERRNAME :$res:"'
ec ===T1
>fd fop open ./t3.x w;x 1
>res fop open ./t3.x W;x 2
fop pass - "$fd" "echo 1;echo .2;echo ._3";x 3 #xxx write on our own
>nil fop rewind "$fd";x 4
readctl create "$fd";x 5
read res;x 6
read res;x 7
read res;x 8
read res;x 9
>nil fop close "$fd";x 10
readctl remove "$fd";x 11
ec ===T2
>fd fop open ./t3.x w;x 20
fop pass - "$fd" "echo X";x 21 #xxx write on our own
>nil fop rewind "$fd";x 22
readctl create "$fd";x 23
read res;x 24
read res;x 25
read res;x 26
read res;x 27
readctl remove "$fd";x 28
>nil fop close "$fd";x 29
ec ===T3
>fd fop open ./t3.x a^;x 30
>res fop open ./t3.x A;x 31
fop pass - "$fd" "echo ._,4";x 32 #xxx write on our own
fop rewind "$fd";x 23
readctl create "$fd";x 34
read res;x 35
read res;x 36
read res;x 37
read res;x 38
read res;x 39
readctl remove "$fd";x 40
fop close "$fd";x 41
ec ===T4
>fd fop open ./t3.x a0^;x 50
fop pass - "$fd" "echo 123";x 51 #xxx write on our own
fop rewind "$fd";x 52
readctl create "$fd";x 53
read res;x 54
read res;x 55
readctl remove "$fd";x 56
fop close "$fd";x 57
__EOT
	#}}}
	cke0 3 0 ./t3 '3318177702 649'

	# mktemp,mkdir,rename,rmdir {{{
	# (<< redirect suffix for Solaris xpg4/bin/sh)
	TMPDIR=$($pwd) $MAILX $ARGS > ./t4 2>$E0 << '__EOT'
commandalias x ec '"$?/$^ERRNAME:$res:"'
>f1 fop mktemp;x
>f2 fop mktemp .xy;x
\if $features =% ,regex,;\if "$f2" =~ '(\.xy)$';\ec "y=$^1";\en;\el;\ec y=.xy;\en
>res fop mkdir;x
>res fop mkdir .ttt;x
>res fop mkdir .ttt/t1/t2 0700 true AU;x
>res fop mkdir .ttt/t1/t2 0700 X;x
>res fop mkdir .ttt/t1/t2 010000 false;x
>res fop mkdir .ttt/t1/t2 0700 no;x
>res fop mkdir .ttt/t1/t2 0700 yes;x
>f3 fop mktemp .yz .ttt;x
\if $features =% ,regex,;\if "$f3" =~ '(\.xy)$';\ec "y=$^1";\en;\el;\ec y=.xy;\en
eval ! echo 1 > "$f1"\; echo 2 > "$f2"\; echo 3 > "$f3" # XXX w/out sh!
>res fop rename ./t4.1 "$f1";x
>res fop rename ./t4.2 "$f2";x
>res fop rename ./t4.3 "$f3";x
>res fop rmdir;x
>res fop rmdir .ttt/t1/t2;x
>res fop rmdir .ttt/t1;x
>res fop rmdir .ttt;x
__EOT
	#}}}
	cke0 4 0 ./t4 '21689569 234'
	ck 4.1 - ./t4.1 '4219530715 2'
	ck 4.2 - ./t4.2 '4192802898 2'
	ck 4.3 - ./t4.3 '4164007125 2'

	# ftruncate,rewind ## position write<-read+truncate {{{
	printf 'ab\ncd\nef\n' > ./t5-in
	<< '__EOT' $MAILX $ARGS > ./t5 2>$E0
commandalias x ec '"$?/$^ERRNAME:"'
commandalias y \if '$res -eq $fd;\ec ok;\el;\ec err;\en'
ec r,bad
>fd fop open ./t5-inx r;x
>fd fop open ./t5-in r;x
readctl create "$fd";x
read res;x "$res"
>res fop ftruncate "$fd";x "<$res>"
eval !cp ./t5-in ./t5.1 # XXX our own
>res fop close "$fd";x;y
readctl remove "$fd";x
ec w,ok
>fd fop open ./t5-in w;x
readctl create "$fd";x
read res;x "$res"
>res fop rewind "$fd";x;y
>res fop ftruncate "$fd";x;y
eval !cp ./t5-in ./t5.2 # XXX our own
>res fop close "$fd";x;y
readctl remove "$fd";x
__EOT
	#}}}
	cke0 5 0 ./t5 '2784691844 146'
	ck 5.1 - ./t5.1 '533590307 9'
	ck0 5.2 - ./t5.2

	# glob {{{
	touch .tz1 .tz2 .tz4 '.tx 3' .tx5
	<< '__EOT' $MAILX $ARGS > ./tglob 2>$E0
commandali x 'ec "?=$? !=$^ERRNAME ^?=$^? ^#=$^#/x=$x ^*<$^*> ^@<"$^@"> ^0<$^0> ^1=$^1 ^2=$^2 ^3=$^3"; ec -----;'
>x fop glob .
if $? -ne 0 && $^ERR -eq $^ERR-NOSYS
	xit 11
en
>x fop glob .tz*
x
>x fop glob .tx*
x
>x fop glob .t[xz]*
x
>x fop glob .t[xz]?
x
>x fop glob .tz* .tx*
x
>x fop glob .tx* .tz*
x
__EOT
	#}}}
	i=$?
	if [ $i -eq 11 ]; then
		t_echoskip '[!glob:no fnmatch(3)]'
	else
		ck_ex0 glob $i
		cke0 glob - ./tglob '3802555029 695'
	fi

	t_epilog "$@"
} #}}}

t_msg_number_list() { #{{{
	t_prolog "${@}"

	#{{{
	{
		gm from 'ex1@am.ple' sub sub1
		gm from 'ex2@am.ple' sub sub2
		gm from 'ex3@am.ple' sub sub3
	} > ./t.mbox

	</dev/null ${MAILX} ${ARGS} -Rf -Y '#
commandalias x ec \"\$?/\$^ERRNAME <\$res>\"
se res
=
x
= +
x
# (dot not moved)
= +
x
= $
x
= ^
x
>res =
x
>res = *
x
se ifs=","
>res = *
x
se ifs=", "
>res = *
x
' ./t.mbox > ./t1 2>${E0}
	#}}}
	cke0 1 0 ./t1 '3152029378 118'

	t_epilog "${@}"
} #}}}
#}}}

# Send/RFC absolute basics {{{
t_addrcodec() { #{{{
	t_prolog "$@"

	if have_feat idna && [ -n "$UTF8_LOCALE" ]; then
		#{{{
		<< '__EOT' LC_ALL=$UTF8_LOCALE $MAILX $ARGS $ADDARG_UNI > ./tidna 2>$E0
commandalias x ec '"$?/$^ERRNAME $res"'
>res addrcodec idn-to blödiän
x
eval >res addr idn-from $res
x
eval >res addr idn-t $res
x
eval >res addr idn-f $res
x
eval addr idn-t $res
x
eval addr idn-f $res
x
__EOT
		#}}}
		cke0 idna 0 ./tidna '133956744 140'
	else
		t_echoskip '[!idna:!IDNA or no UTF-8 locale]'
	fi

	#{{{ explode
	$cat > ./texp.rc <<'__EOT'
commandalias x ec '"$?/$^ERRNAME: $^?/$^#: <$^0>"; call y "$^@"'
define y {
	if $# -le 0; retu; en
	local se fs
	if $i -lt 0 || $1 -ge $((1<<25)); se fs=ERR; en
	if $features =% ,+cmd-csop,
		local >fsx csop chr $(($1 & 0xFF))
		se fs=$fs$fsx
	en
	if $(($1 & (1<<11))); se fs=$fs':0'; en
	if $(($1 & (1<<11))); se fs=$fs':0'; en
	if $(($1 & (1<<12))); se fs=$fs':1'; en
	if $(($1 & (1<<13))); se fs=$fs':2'; en
	if $(($1 & (1<<14))); se fs=$fs':3'; en
	if $(($1 & (1<<15))); se fs=$fs':4'; en
	if $(($1 & (1<<16))); se fs=$fs':5'; en
	if $(($1 & (1<<17))); se fs=$fs':6'; en
	if $(($1 & (1<<18))); se fs=$fs':7'; en
	if $(($1 & (1<<19))); se fs=$fs':8'; en
	if $(($1 & (1<<20))); se fs=$fs':9'; en
	if $(($1 & (1<<21))); se fs=$fs':10'; en
	if $(($1 & (1<<22))); se fs=$fs':11'; en
	if $(($1 & (1<<23))); se fs=$fs':12'; en
	if $(($1 & (1<<24))); se fs=$fs':13'; en
	ec "  $#: <$1>$fs <$2> <$3> <$4> <$5>"
	shift 5
	xcall y "$@"
}
__EOT

	<< '__EOT' $MAILX $ARGS > ./texplode 2>$E0
source ./texp.rc
addrcodec explode "a" < b @ 	c >  	 , (du) , "d"<e@f>,g"h"i<j@k>
x
addr ex  	  G  	   :"a" < b @	 c > 	  , (du) , "d"<e@f>;,g""h<i"j"@k>
x
addr ex :"a" < b @	c >	, "d"<e@f>;,g<h"i"j@k>
x
addr ex a.b <c@d>, e @ f
x
addr ex a" <c@d>
x
__EOT
	cke0 explode 0 ./texplode '4053270555 562'
	#}}}

	#{{{
	<< '__EOT' $MAILX $ARGS > ./tskin 2>$E0
commandalias x ec '"$?/$^ERRNAME $res"'
mlist the@bus.dear
mlsubscribe the@bike.dear
#
>res addrcodec skin "run" for (my darling) <the@bus.dear> (believe me)
x
>res addr skinlist real love <the@bus.dear>
x
>res addr sk "ra" ra <the@bike.dear>
x
>res eval addr skinl $res
x
>res addr sk (xyz) b@ig.v8
x
>res eval addr skinl $res
x
addr sk (xyz) b@ig.v8
x
eval addr skinl $res
x
__EOT
	#}}}
	cke0 skin 0 ./tskin '1072730927 160'

	#{{{ v15 drop
	<< '__EOT' $MAILX $ARGS > ./ted 2>$E0
commandalias x ec '"$?/$^ERRNAME $res"'
>res addrcodec e 1 <doog@def>
x
eval >res addrcodec d "$res"
x
>res addrcodec e 2 . <doog@def>
x
eval >res addrcodec d "$res"
x
>res addrcodec e 3 Sauer Dr. <doog@def>
x
eval >res addrcodec d "$res"
x
>res addrcodec e 3.50 Sauer (Ma) Dr. <doog@def>
x
eval >res addrcodec d "$res"
x
>res addrcodec e 3.51 Sauer (Ma) "Dr." <doog@def>
x
eval >res addrcodec d "$res"
x
#
>res addrcodec +e 4 Sauer (Ma) Dr. <doog@def>
x
eval >res addrcodec d "$res"
x
>res addrcodec +e 5 Sauer (Ma) Braten Dr. <doog@def>
x
eval >res addrcodec d "$res"
x
>res addrcodec +e 6 Sauer (Ma) Braten Dr. (Heu) <doog@def>
x
eval >res addrcodec d "$res"
x
>res addrcodec +e 7 Sauer (Ma) Braten Dr. (Heu) <doog@def> (bu)
x
eval >res addrcodec d "$res"
x
>res addrcodec +e 8 \
	Dr. Sauer (Ma) Braten Dr. (Heu) <doog@def> (bu) Boom. Boom
x
eval >res addrcodec d "$res"
x
>res addrcodec +e 9 Dr.Sauer(Ma)Braten Dr. (Heu) <doog@def>
x
eval >res addrcodec d "$res"
x
>res addrcodec +e 10 (Ma)Braten Dr. (Heu) <doog@def>
x
eval >res addrcodec d "$res"
x
>res addrcodec +e 11 (Ma)Braten Dr"." (Heu) <doog@def>
x
eval >res addrcodec d "$res"
x
>res addrcodec +e 12 Dr.		Sauer  (Ma)   Braten		Dr.	(u) <doog@def>
x
eval >res addrcodec d "$res"
x
>res addrcodec +e 13(Ma)Braten	  Dr.		 (Heu)	  <doog@def>
x
eval >res addrcodec d "$res"
x
>res addrcodec +e 14 Hey, Du <doog@def> Wie() findet Dr. das? ()
x
eval >res addrcodec d "$res"
x
>res addrcodec +e 15 \
	Hey, Du <doog@def> Wie() findet "" Dr. "" das? ()
x
eval >res addrcodec d "$res"
x
>res addrcodec +e 16 \
	"Hey," "Du" <doog@def> "Wie()" findet "" Dr. "" das? ()
x
eval >res addrcodec d "$res"
x
>res addrcodec +e 17 \
	"Hey" Du <doog@def> "Wie() findet " " Dr. """ das? ()
x
eval >res addrcodec d "$res"
x
>res addrcodec +e 18 \
	<doog@def> "Hey" Du "Wie() findet " " Dr. """ das? ()
x
eval >res addrcodec d "$res"
x
>res addrcodec +e 19 Hey\,\"  <doog@def> "Wie()" findet \" Dr. \" das?
x
eval >res addrcodec d "$res"
x
#
>res addrcodec ++e 20 Hey\,\"  <doog@def> "Wie()" findet \" Dr. \" das?
x
>res addrcodec ++e 21 Hey\,\""	<doog@def> "Wie()" findet \" Dr. \" das?
x
eval >res addrcodec d "$res"
x
#
>res addrcodec \
	+++e 22 Hey\\,\"	<doog@def> "Wie()" findet \" Dr. \" das?
x
eval >res addrcodec d "$res"
x
#
>res addrcodec s \
	"23 Hey\\,\\\" \"Wie" () "\" findet \\\" Dr. \\\" das?" <doog@def>
x
#
# Fix for [f3852f88]
>res addrcodec ++e <from2@exam.ple> 100 (comment) "Quot(e)d"
x
eval >res addrcodec d "$res"
x
>res addrcodec e <from2@exam.ple> 100 (comment) "Quot(e)d"
x
eval >res addrcodec d "$res"
x
__EOT
	#}}}
	cke0 ed 0 ./ted '1047317989 2612'

	if have_feat idna && [ -n "$UTF8_LOCALE" ]; then
		#{{{
		<< '__EOT' LC_ALL=$UTF8_LOCALE $MAILX $ARGS $ADDARG_UNI > ./ted-idna 2>$E0
commandalias x ec '"$?/$^ERRNAME $res"'
>res addrcodec e		(heu) <du@blödiän> "stroh" du	 
x
eval >res addrcodec d "$res"
x
>res addrcodec e			<du@blödiän>   du		
x
eval >res addrcodec d "$res"
x
>res addrcodec e		 du	 <du@blödiän>	
x
eval >res addrcodec d "$res"
x
>res addrcodec e			 <du@blödiän>	 
x
eval >res addrcodec d "$res"
x
>res addrcodec e			 du@blödiän	  
x
eval >res addrcodec d "$res"
x
__EOT
		#}}}
		cke0 ed-idna 0 ./ted-idna '498775983 326'
	else
		t_echoskip '[!ed-idna:!IDNA or no UTF-8 locale]'
	fi

	#{{{ v15 drop
	<< '__EOT' $MAILX $ARGS > ./ted-skin 2>$E0
commandalias x ec '"$?/$^ERRNAME $res"'
mlist isa1@list
mlsubscribe isa2@list
#
>res addrcodec skin Hey\\,\"  <isa0@list> "Wie()" find \" Dr. \" das?
x
>res addrcodec skinlist Hey\\,\"  <isa0@list> "Wie()" find \" Dr. \" das?
x
>res addrcodec skin Hey\\,\"  <isa1@list> "Wie()" find \" Dr. \" das?
x
>res addrcodec skinlist \
	Hey\\,\"  <isa1@list> "Wie()" find \" Dr. \" das?
x
>res addrcodec skin Hey\\,\"  <isa2@list> "Wie()" find \" Dr. \" das?
x
>res addrcodec skinlist Hey\\,\"  <isa2@list> "Wie()" find \" Dr. \" das?
x
__EOT
	#}}}
	cke0 ed-skin 0 ./ted-skin '1391779299 104'

	t_epilog "$@"
} #}}}

t_headerpick() { #{{{
	t_prolog "${@}"

	t__x1_msg > ./tmbox

	#{{{
	</dev/null ${MAILX} ${ARGS} -Rf -Y '#
commandalias x \ec \"--- \$?/\$^ERRNAME,\"
\ec --- 1
\headerpick
x2
\type
x3
\headerpick type ignore from_ mail-followup-to in-reply-to DATE MESSAGE-ID STATUS ba:l
x4
\headerpick
x5
\type
x6
\unheaderpick type ignore from_ DATE STATUS
x7
\headerpick
x8
\type
x9
\unheaderpick type ignore from_ ba:l
\se x=$? y=$^ERRNAME
\ec "--- $x/$y, 10"
\unheaderpick type ignore *
x11
\headerpick
x12
\type
x13
\headerp type re subject
x14
\type
x15
\headerp type re *
x16
\type
x17
\unheaderp type re *
x18
\headerp type ig subject
x19
\type
x20
\headerp type ig *
x21
\type
x22
\unheaderp type ig *
x23
\type
#	' ./tmbox > ./t1 2>${EX}
	#}}}
	ck 1 0 ./t1 '2070719397 3919' '2678545530 152'

	if have_feat regex; then
		#{{{
		</dev/null ${MAILX} ${ARGS} -Y '#
commandalias x \echo \"--- \$?/\$^ERRNAME,\"
\headerpick type retain \
bcc cc date from sender subject to \
message-id mail-followup-to reply-to user-agent
x1
\headerpick forward retain \
cc date from message-id list-id sender subject to \
mail-followup-to reply-to
x2
\headerpick save ignore ^Original-.*$ ^X-.*$ ^DKIM.*$
x3
\headerpick top retain To Cc
\ec "--- $?/$^ERRNAME, 4 ---"
\headerpick
x5
\headerpick type
x6
\headerpick forward
x7
\headerpick save
x8
\headerpick top
\ec "--- $?/$^ERRNAME, 9 ---"
\unheaderpick type retain message-id mail-followup-to reply-to user-agent
x10
\unheaderpick save ignore ^X-.*$ ^DKIM.*$
x11
\unheaderpick forward retain *
\ec "--- $?/$^ERRNAME, 12 ---"
\headerpick
x13
\headerpick type
x14
\headerpick save
\ec "--- $?/$^ERRNAME, 15 --"
\unheaderpick type retain *
x16
\unheaderpick forward retain *
x17
\unheaderpick save ignore *
x18
\unheaderpick top retain *
\ec "--- $?/$^ERRNAME, 19 --"
\headerpick
x20
#		' > ./t2 2>${EX}
		#}}}
		ck 2 0 ./t2 '2498393046 2323' '4015855337 55'
	else
		t_echoskip '[!2:!REGEX]'
	fi

	#{{{object
	</dev/null ${MAILX} ${ARGS} -Y '
commandalias x \echo \"--- \$?/\$^ERRNAME,\"
headerp create au;x1
headerp create au1;x2
headerp create au2;x3
headerp create au3;x4
headerp create au;x5
headerp create .au;x6
headerp;x7
headerp au ret add bla1;x8
headerp au1 ign add bla2;x9
headerp ass au2 au;x10
headerp ass au3 au1;x11
headerp;x12
headerp joi au2 au3;x13
headerp joi au3 au;x14
headerp;x15
headerp rem au3;x16
headerp rem au;x17
headerp rem au1;x18
headerp rem au2;x19
headerp;x20
#
headerp crea au1;x21
headerp crea au2;x22
headerp au1 ign add du du du du du du du au1;x23
headerp au2 ign add au2 from from from from from;x24
headerp joi au1 au2;x25
headerp;x26
	' > ./t3 2>${EX}
	#}}}
	ck 3 0 ./t3 '3721136776 1564' '4195608296 125'

	t_epilog "${@}"
} #}}}

t_can_send_rfc() { #{{{
	t_prolog "$@"

	</dev/null $MAILX $ARGS u@h > ./t0.mbox 2>$EX
	ck 0 0 ./t0.mbox '3215459377 97' '3597477661 59'

	</dev/null $MAILX $ARGS -Smta=test://./t.mbox -s Sub.1 receiver@number.1 > $E0 2>&1
	cke0 1 0 ./t.mbox '550126528 126'

	</dev/null $MAILX $ARGS -Smta=test://./t.mbox -s Sub.2 \
		-b bcc@no.1 -b bcc@no.2 -b bcc@no.3 \
		-c cc@no.1 -c cc@no.2 -c cc@no.3 \
		to@no.1 to@no.2 to@no.3 \
		> $E0 2>&1
	cke0 2 0 ./t.mbox '3259888945 324'

	</dev/null $MAILX $ARGS -Smta=test://./t.mbox -s Sub.2no \
		-b bcc@no.1\ \ bcc@no.2 -b bcc@no.3 \
		-c cc@no.1,cc@no.2 -c cc@no.3 \
		to@no.1,to@no.2 to@no.3 \
		> $EX 2>&1
	ck 2no 4 ./t.mbox '3350946897 468' '1108872063 205'

	# XXX NOTE we cannot test "cc@no1 <cc@no.2>" because our stupid parser
	# XXX would not treat that as a list but look for "," as a separator
	</dev/null $MAILX $ARGS -Smta=test://./t.mbox -Sfullnames -s Sub.3 \
		-T 'bcc?single: bcc@no.1, <bcc@no.2>' -T bcc:\ bcc@no.3 \
		-T cc?si\ \ :\ \ 'cc@no.1, <cc@no.2>' -T cc:\ cc@no.3 \
		-T to?:\ to@no.1,'<to@no.2>' -T to:\ to@no.3 \
		> $EX 2>$E0
	cke0 3 0 ./t.mbox '1453534480 678'

	</dev/null $MAILX $ARGS -Smta=test://./t.mbox -Sfullnames -s Sub.4 \
		-T 'bcc: bcc@no.1, <bcc@no.2>' -T bcc:\ bcc@no.3 \
		-T cc:\ 'cc@no.1, <cc@no.2>' -T cc\ \ :\ \ cc@no.3 \
		-T to\ :to@no.1,'<to@no.2>' -T to:\ to@no.3 \
		> $E0 2>&1
	cke0 4 0 ./t.mbox '535767201 882'

	# Two test with a file-based MTA
	$cat <<_EOT > ./tmta.sh
#!$SHELL -
(echo 'From reproducible_build Wed Oct  2 01:50:07 1996' && $cat && echo pardauz && echo) > ./t.mbox
_EOT
	$chmod 0755 ./tmta.sh

	</dev/null $MAILX $ARGS -Smta=./tmta.sh -s Sub.mta-1 receiver@number.1 > $E0 2>&1
	cke0 5 0 ./t.mbox '2384401657 138'

	</dev/null $MAILX $ARGS -Smta=file://./tmta.sh -s Sub.mta-2 receiver@number.1 > $E0 2>&1
	cke0 6 0 ./t.mbox '3006460737 138'

	# Command
	</dev/null $MAILX $ARGS -Smta=test \
		-Y '#
mail hey@exam.ple
~s Subject 1
Body1
~.
echo "$?/$^ERRNAME"
#	' > ./t7 2>$E0
	cke0 7 0 ./t7 '951018449 138'

	## *record*, *outfolder*, with and without *mta-bcc-ok*
	$mkdir tfolder
	xfolder="$($pwd)"/tfolder

	$cat <<_EOT > ./tmta.sh
#!$SHELL -
(echo 'From reproducible_build Wed Oct  2 01:50:07 1996' && $cat && echo 'ARGS: '"\$@" && echo) > ./t.mbox
_EOT
	$chmod 0755 ./tmta.sh

	t_it() {
		tno=$1
		shift
		</dev/null $MAILX $ARGS -Smta=./tmta.sh -Sfolder="$xfolder" "$@" \
			-s Sub.mta-1 \
			-b bcc@no.1 -b bcc@no.2 -b bcc@no.3 \
			-c cc@no.1 -c cc@no.2 -c cc@no.3 \
			to@no.1 to@no.2 to@no.3 \
			receiver@number.1 > $E0 2>&1
		return $?
	}

	t_it 8 -Snomta-bcc-ok
	cke0 8 0 ./t.mbox '1365032629 292'

	t_it 9 -Snomta-bcc-ok -Srecord=trec9
	cke0 9 0 ./t.mbox '1365032629 292'
	ck 9-2 - ./trec9 '160206230 221'

	t_it 10 -Srecord=./trec10
	cke0 10 0 ./t.mbox '3085765596 326'
	ck 10-2 - ./trec10 '160206230 221'

	t_it 11 -Snomta-bcc-ok -Srecord=trec11_12 -Soutfolder
	cke0 11 0 ./t.mbox '1365032629 292'
	ck 11-2 - ./tfolder/trec11_12 '160206230 221'
	# That is appends to an MBOX
	t_it 12 -Srecord=trec11_12 -Soutfolder
	cke0 12 0 ./t.mbox '3085765596 326'
	ck 12-2 - ./tfolder/trec11_12 '1618754846 442'

	### More RFC cases

	## From: and Sender:
	</dev/null $MAILX $ARGS -s ubject -S from=a@b.org,b@b.org,c@c.org -S sender=a@b.org to@exam.ple > ./t13 2>$E0
	cke0 13 0 ./t13 '2837699804 203'

	# ..if From: is single mailbox and Sender: is same, no Sender:
	</dev/null $MAILX $ARGS -s ubject -S from=a@b.org -S sender=a@b.org to@exam.ple > ./t14 2>$E0
	cke0 14 0 ./t14 '3373917180 151'

	# Ensure header line folding works out, with/out *mta-bcc-ok*
	</dev/null $MAILX $ARGS -S mta=./tmta.sh \
		-s ubject -Y 'Hi!' \
		-b bcc-long-name-that-causes-wrap@no.1 \
		-b bcc-long-name-that-causes-wrap@no.2 \
		-b bcc-long-name-that-causes-wrap@no.3 \
		-b bcc-long-name-that-causes-wrap@no.4 \
		-c cc-long-name-that-causes-wrap@no.1 \
		-c cc-long-name-that-causes-wrap@no.2 \
		-c cc-long-name-that-causes-wrap@no.3 \
		-c cc-long-name-that-causes-wrap@no.4 \
		to-long-name-that-causes-wrap@no.1 \
		to-long-name-that-causes-wrap@no.2 \
		to-long-name-that-causes-wrap@no.3 \
		to-long-name-that-causes-wrap@no.4 \
		> $E0 2>&1
	cke0 15 0 ./t.mbox '3193007256 998'

	</dev/null $MAILX $ARGS -S mta=./tmta.sh -S nomta-bcc-ok \
		-s ubject -Y 'Hi!' \
		-b bcc-long-name-that-causes-wrap@no.1 \
		-b bcc-long-name-that-causes-wrap@no.2 \
		-b bcc-long-name-that-causes-wrap@no.3 \
		-b bcc-long-name-that-causes-wrap@no.4 \
		-c cc-long-name-that-causes-wrap@no.1 \
		-c cc-long-name-that-causes-wrap@no.2 \
		-c cc-long-name-that-causes-wrap@no.3 \
		-c cc-long-name-that-causes-wrap@no.4 \
		to-long-name-that-causes-wrap@no.1 \
		to-long-name-that-causes-wrap@no.2 \
		to-long-name-that-causes-wrap@no.3 \
		to-long-name-that-causes-wrap@no.4 \
		> $E0 2>&1
	cke0 16 0 ./t.mbox '2175359047 843'

	# test:// ignores *mta-bcc-ok*
	</dev/null $MAILX $ARGS -S mta=test -S nomta-bcc-ok -s v -Y 'x' -b b@y -b c@z a@x > ./t17 2> $E0
	cke0 17 0 ./t17 '2647141096 124'
	</dev/null $MAILX $ARGS -S mta=test://./t18 -S nomta-bcc-ok -s w -Y 'y' -b b@y -b c@z a@x > $E0 2>&1
	cke0 18 0 ./t18 '250796110 124'
	</dev/null $MAILX $ARGS -S mta=test://./t19 -S nomta-bcc-ok -s w -Y 'y' -b b@y -b c@z > $E0 2>&1
	cke0 19 0 ./t19 '1221654526 116'

	# test:// honours *mbox-fcc-and-pcc*
	</dev/null $MAILX $ARGS -S mta=test -S mbox-fcc-and-pcc -s v ./t20 > $E0 2>&1
	cke0 20.1 0 ./t20 '477022396 100'
	</dev/null $MAILX $ARGS -S mta=test -S mbox-fcc-and-pcc -s v ./t20 > $E0 2>&1
	cke0 20.2 0 ./t20 '1063092333 200'
	</dev/null $MAILX $ARGS -S mta=test -S nombox-fcc-and-pcc -s v ./t20 > $E0 2>&1
	cke0 20.3 0 ./t20 '247300649 50'

	t_epilog "$@"
} #}}}

t_mta_args() { #{{{
	t_prolog "${@}"

	${cat} <<-_EOT > ./tmta.sh
		#!${SHELL} -
		(
			echo '\$#='\${#}
			echo '\$0='\${0}
			while [ \${#} -gt 0 ]; do
				echo 'ARG<'"\${1}"'>'
				shift
			done
		) > ./t.mbox
	_EOT
	${chmod} 0755 ./tmta.sh

	</dev/null ${MAILX} ${ARGS} -Smta=./tmta.sh -s t r@e.c > ${E0} 2>&1
	cke0 1 0 ./t.mbox '137783094 45'

	</dev/null ${MAILX} ${ARGS} -Smta=./tmta.sh -s t -S metoo r@e.c > ${E0} 2>&1
	cke0 2 0 ./t.mbox '2700843329 53'

	</dev/null ${MAILX} ${ARGS} -Smta=./tmta.sh -s t -S metoo -S verbose r@e.c > ${E0} 2>&1
	cke0 3 0 ./t.mbox '2202430763 61'

	</dev/null ${MAILX} ${ARGS} -Smta=./tmta.sh -s t -S metoo -S verbose -S mta-no-default-arguments \
		r@e.c > ${E0} 2>&1
	cke0 4 0 ./t.mbox '2206079536 29'

	#
	</dev/null ${MAILX} ${ARGS} -Smta=./tmta.sh -s t -S mta-no-default-arguments -S mta-no-recipient-arguments \
		r1@e.c r2@e.c > ${E0} 2>&1
	cke0 5 0 ./t.mbox '2135964332 18'

	</dev/null ${MAILX} ${ARGS} -Smta=./tmta.sh -s t -S mta-no-recipient-arguments r1@e.c r2@e.c > ${E0} 2>&1
	cke0 6 0 ./t.mbox '745357308 34'

	# *mta-bcc-ok* tested in can_send_rfc()

	#
	</dev/null ${MAILX} ${ARGS} -Smta=./tmta.sh -s t -S mta-arguments='-t -X "/tmp/my log"' r@e.c > ${E0} 2>&1
	cke0 7 0 ./t.mbox '1146999542 78'

	</dev/null ${MAILX} ${ARGS} -Smta=./tmta.sh -s t \
		-S mta-no-default-arguments -S mta-arguments='-t -X "/tmp/my log"' r@e.c > ${E0} 2>&1
	cke0 8 0 ./t.mbox '2762392930 62'

	# NOBATCH_!
	</dev/null ${MAILX} ${NOBATCH_ARGS} -Smta=./tmta.sh -s t -S mta-arguments='-t -X "/tmp/my log"' \
		r@e.c -- -x -y -z > ${E0} 2>${EX}
	ck_exx 9
	ck0 9-err - ${E0} '3261692955 91'

	</dev/null ${MAILX} ${NOBATCH_ARGS} -Smta=./tmta.sh -s t \
		-S mta-arguments='-t -X "/tmp/my log"' -S expandargv r@e.c -- -x -y -z > ${E0} 2>&1
	cke0 10 0 ./t.mbox '3004936903 102'

	</dev/null ${MAILX} ${NOBATCH_ARGS} -Smta=./tmta.sh -s t \
		-S mta-no-default-arguments -S mta-arguments='-t -X "/tmp/my log"' -S expandargv \
		r@e.c -- -x -y -z > ${E0} 2>&1
	cke0 11 0 ./t.mbox '1392240145 86'

	</dev/null ${MAILX} ${NOBATCH_ARGS} -Smta=./tmta.sh -s t \
		-S expandargv=fail r@e.c -- -x -y -z > ${E0} 2>${EX}
	ck_exx 12
	ck0 12-err - ${E0} '3261692955 91'

	</dev/null ${MAILX} ${NOBATCH_ARGS} -Smta=./tmta.sh -s t \
		-S expandargv=restrict r@e.c -- -x -y -z > ${E0} 2>${EX}
	ck_exx 13
	ck0 13-err - ${E0} '3261692955 91'

	</dev/null ${MAILX} ${NOBATCH_ARGS} -Smta=./tmta.sh -s t \
		-S expandargv=restrict -~ r@e.c -- -x -y -z > ${E0} 2>&1
	cke0 14 0 ./t.mbox '1330910444 69'

	</dev/null ${MAILX} ${NOBATCH_ARGS} -Smta=./tmta.sh -s t \
		-S expandargv=restrict -# r@e.c -- -x -y -z > ${E0} 2>&1
	cke0 15 0 ./t.mbox '1330910444 69'

	# *mta-argv0* cannot be tested via shell

	## Important to test other but send-only mode
	printf 'mail r@e.c\n~s t\n~.' |
		${MAILX} ${NOBATCH_ARGS} -Smta=./tmta.sh -R -S expandargv -# -- -x -y -z > ${E0} 2>&1
	cke0 16 0 ./t.mbox '1330910444 69'

	t_epilog "${@}"
} #}}}

t_reply() { #{{{
	# Alternates and ML related address massage etc. somewhere else
	t_prolog "${@}"

	gm sub reply from 1 to 2 cc 2 > "${MBOX}"

	## Base (does not test "recipient record")
	t_it() {
		</dev/null ${MAILX} ${ARGS} -Rf -Y "${2}${1}"'
r1
~.
		ec "1:$?/$^ERRNAME"
		set fullnames escape=!; '${1}'
r2 fullnames
!.
		ec "2:$?/$^ERRNAME"
		set recipients-in-cc nofullnames; '${1}'
r3 recipients-in-cc
!.
		ec "3:$?/$^ERRNAME"
		uns recipients-in-cc; '${1}'
r4
!.
		ec "4:$?/$^ERRNAME"
		#' \
			"${MBOX}" > ./.tall 2>${E0}
		return ${?}
	}

	t_it reply
	cke0 1 0 ./.tall '4164251531 851'
	t_it Reply
	cke0 2 0 ./.tall '3034955332 591'
	t_it reply 'set flipr;'
	cke0 3 0 ./.tall '3034955332 591'
	t_it Reply 'set flipr;'
	cke0 4 0 ./.tall '4164251531 851'

	## Dig the errors
	gm sub reply-no-addr > ./.tnoaddr

	# MBOX will deduce addressee from From_ line..
	</dev/null ${MAILX} ${ARGS} -R -Sescape=! -Y '#
	File ./.tnoaddr; reply # Takes addressee from From_ line :(
body1
!.
	ec "1:$?/$^ERRNAME"
	File '"${MBOX}"'; se ea=$expandaddr expandaddr=-all; reply
body2
!.
	ec "2:$?/$^ERRNAME"; se expandaddr=$ea; reply 10 # BADMSG
	ec "3:$?/$^ERRNAME"; reply # cannot test IO,NOTSUP,INVAL
body3
!.
	ec "4:$?/$^ERRNAME"
	#' \
		> ./.tall 2>${EX}
	ck 5 0 ./.tall '3088217220 382' '1811194911 563'

	# ..but Maildir will not
	if have_feat maildir; then
		${mkdir} -p .tdir .tdir/tmp .tdir/cur .tdir/new
		${sed} 1d < ./.tnoaddr > .tdir/new/sillyname

		</dev/null ${MAILX} ${ARGS} -R -Sescape=! -Y '#
		File ./.tdir; reply
body1
!.
		ec "1:$?/$^ERRNAME"
		File '"${MBOX}"'; se ea=$expandaddr expandaddr=-all; reply
body2
!.
		ec "2:$?/$^ERRNAME"; se expandaddr=$ea; reply 10 # BADMSG
		ec "3:$?/$^ERRNAME";reply # cannot test IO,NOTSUP,INVAL
body3
!.
		ec "4:$?/$^ERRNAME"
		#' \
			> ./.tall 2>${EX}
		ck 7 0 ./.tall '3631170341 244' '1895344544 648'
	else
		t_echoskip '[!7:!MAILDIR]'
	fi

	## Ensure action on multiple messages
	gm sub reply2 from from2@exam.ple body body2 >> "${MBOX}"

	t_it() {
		</dev/null ${MAILX} ${ARGS} -Rf -Sescape=! -Y '#
		'${1}' 1 2
repbody1
!.
repbody2
!.
		ec "1:$?/$^ERRNAME"; '${2}' 1 2
Repbody1
!.
		ec "2:$?/$^ERRNAME"
		#' \
			"${MBOX}" > ./.tall 2>${E0}
		cke0 ${3} 0 ./.tall '283309820 502'
		if [ ${#} -eq 4 ]; then
			echo * > ./.tlst
			ck ${3}-1 - ./.tlst '1649520021 12'
			ck ${3}-2 - ./from1 '1501109193 347'
			ck ${3}-3 - ./from2 '2154231432 137'
		fi
	}

	t_it reply Reply 9
	t_it respond Respond 10
	t_it followup Followup 11 yes
	${rm} -f from1 from2

	## *record*, *outfolder* (reuses $MBOX)
	${mkdir} .tfolder

	#{{{
	t_it() {
		</dev/null ${MAILX} ${ARGS} -Rf -Sescape=! -Sfolder=$(${pwd})/.tfolder -Y '#
		'${1}' 1 2
repbody1
!.
repbody2
!.
		ec "1:$?/$^ERRNAME"; '${2}' 1 2
Repbody3
!.
		ec "2:$?/$^ERRNAME"; se record=.trec'${4}'; '${1}' 1 2
repbody4
!.
repbody5
!.
		ec "3:$?/$^ERRNAME"; '${2}' 1 2
Repbody6
!.
		ec "4:$?/$^ERRNAME"; se outfolder norecord
		'${1}' 1 2
repbody1
!.
repbody2
!.
		ec "1:$?/$^ERRNAME"; '${2}' 1 2
Repbody3
!.
		ec "2:$?/$^ERRNAME"; se record=.trec'${4}'; '${1}' 1 2
repbody4
!.
repbody5
!.
		ec "3:$?/$^ERRNAME"; '${2}' 1 2
Repbody6
!.
		ec "4:$?/$^ERRNAME"
		#' \
			"${MBOX}" > ./.tall 2>${E0}
		cke0 ${3} 0 ./.tall '3410330303 2008'
		if [ ${#} -ne 5 ]; then
			ck ${4} - ./.trec${4} '3044885336 484'
			ck ${4}-1 - ./.tfolder/.trec${4} '3044885336 484'
		else
			[ -f ./.trec${4} ]; ck_exx ${4}
			echo * > ./.tlst
			ck ${4}-1 - ./.tlst '1649520021 12'
			ck ${4}-2 - ./from1 '2668975631 694'
			ck ${4}-3 - ./from2 '225462887 274'
			[ -f ./.tfolder/.trec${4} ]; ck_exx ${4}-4
			( cd .tfolder && echo * > ./.tlst )
			ck ${4}-5 - ./.tfolder/.tlst '1649520021 12'
			ck ${4}-6 - ./.tfolder/from1 '2668975631 694'
			ck ${4}-7 - ./.tfolder/from2 '225462887 274'
		fi
	}
	#}}}

	t_it reply Reply 12 13
	t_it respond Respond 14 15
	t_it followup Followup 16 17 yes
	#${rm} -f from1 from2

	t_epilog "${@}"
} #}}}

t_forward() { #{{{
	t_prolog "${@}"

	gm sub fwd1 body origb1 from 1 to 2 > "${MBOX}"
	gm sub fwd2 body origb2 from 1 to 1 >> "${MBOX}"

	#{{{ Base (does not test "recipient record")
	t_it() {
		</dev/null ${MAILX} ${ARGS} -Rf -Y ${1}' . "du <ex1@am.ple>"
b1
~.
		ec "1:$?/$^ERRNAME"; echoerr 1:done
		se fullnames escape=!
		'${1}' 1 "du <ex2@am.ple>"
b2 fullnames
!.
		ec "2:$?/$^ERRNAME"; echoerr 2:done
		# Some errors
		se nofullnames ea=$expandaddr expandaddr=-all
		'${1}' ` "du <ex3@am.ple>"
b3
!.
		ec "3:$?/$^ERRNAME"; echoerr 3:done
		se expandaddr=$ea
		'${1}' ` ex4-nono@am.ple ex4@am.ple # the first is a non-match msglist
b4
!.
		ec "4:$?/$^ERRNAME"; echoerr 4:done
		'${1}' # TODO not yet possible b5 !.
		ec "5:$?/$^ERRNAME"; echoerr 5:done
		se expandaddr=$ea
		'${1}' 1 2 ex6@am.ple
b6-1
!.
b6-2
!.
		ec "6:$?/$^ERRNAME"; echoerr 6:done
		se forward-add-cc fullnames
		'${1}' . ex7@am.ple
b7
!.
		ec "7:$?/$^ERRNAME"; echoerr 7:done
		se nofullnames
		'${1}' . ex8@am.ple
b8
!.
		ec "8:$?/$^ERRNAME"; echoerr 8:done
		#' \
			"${MBOX}" > ./.tall 2>${EX}
		return ${?}
	}
	#}}}

	t_it forward
	ck 1 0 ./.tall '2356713156 2219' '3379271374 422'

	t_it Forward
	ck 3 0 ./.tall '2356713156 2219' '3379271374 422'
	${rm} -f ex*

	#{{{ *record*, *outfolder* (reuses $MBOX)
	${mkdir} .tfolder

	t_it() {
		</dev/null ${MAILX} ${ARGS} -Rf -Sescape=! -Sfolder=$(${pwd})/.tfolder -Y '#
		'${1}' 1 ex1@am.ple
b1
!.
		ec "1:$?/$^ERRNAME"; se record=.trec'${2}'; '${1}' 1 ex2@am.ple
b2
!.
		ec "2:$?/$^ERRNAME"; se outfolder norecord; '${1}' 2 ex1@am.ple
b3
!.
		ec "3:$?/$^ERRNAME"; se record=.trec'${2}'; '${1}' 2 ex2@am.ple
b4
!.
		ec "4:$?/$^ERRNAME"
		#' \
			"${MBOX}" > ./.tall 2>${E0}
		cke0 ${2} 0 ./.tall '3180366037 1212'
		if [ ${#} -ne 4 ]; then
			ck ${3}-1 - ./.trec${2} '1769129556 304'
			ck ${3}-2 - ./.tfolder/.trec${2} '2335391111 284'
		else
			[ -f ./.trec${2} ]; ck_exx ${3}
			echo * > ./.tlst
			ck ${3}-1 - ./.tlst '2020171298 8'
			ck ${3}-2 - ./ex1 '1512529673 304'
			ck ${3}-3 - ./ex2 '1769129556 304'
			[ -f ./.tfolder/.trec${2} ]; ck_exx ${3}-4
			( cd .tfolder && echo * > ./.tlst )
			ck ${3}-5 - ./.tfolder/.tlst '2020171298 8'
			ck ${3}-6 - ./.tfolder/ex1 '2016773910 284'
			ck ${3}-7 - ./.tfolder/ex2 '2335391111 284'
		fi
	}
	#}}}

	t_it forward 5 6
	t_it Forward 7 8 yes
	#${rm} -f ex*

	#{{{ Injections, headerpick selection
	${rm} -f "${MBOX}"
	t__x2_msg > ./.tmbox

	<< '__EOT' ${MAILX} ${ARGS} -Smta=test://"$MBOX" -Rf -Sescape=! ./.tmbox >./.tall 2>${E0}
se quote=noheading forward-inject-head
forward 1 ex1@am.ple
b1
!.
headerpick forward retain cc from subject to
forward 1 ex1@am.ple
b2
!.
unheaderpick forward retain *
forward 1 ex1@am.ple
b3
!.
headerpick forward ignore in-reply-to reply-to message-id status
set forward-inject-head=% forward-inject-tail=%
forward 1 ex1@am.ple
b4
!.
set forward-inject-head=$'(%%a=%a %%d=%d %%f=%f %%i=%i %%n=%n %%r=%r)\n' \
	forward-inject-tail=$'(%%a=%a %%d=%d %%f=%f %%i=%i %%n=%n %%r=%r)\n'
forward 1 ex1@am.ple
b5
!.
set showname datefield=%y nodatefield-markout-older
forward 1 ex1@am.ple
b6
!.
__EOT
	#}}}
	ck_ex0 9-estat
	${cat} ./.tall >> "${MBOX}"
	cke0 9 - "${MBOX}" '2976943913 2916'

	# forward-as-attachment
	</dev/null ${MAILX} ${ARGS} -Rf \
			-Sescape=! \
			-S forward-inject-head=.head. \
			-S forward-inject-tail=.tail. \
			-S forward-as-attachment \
			-Y 'headerpick forward retain subject to from' \
			-Y 'forward ex1@am.ple' -Y b1 -Y !. \
			-Y 'unset forward-as-attachment' \
			-Y 'forward ex1@am.ple;b2' -Y !. \
			./.tmbox >./.tall 2>${E0}
	cke0 10 0 ./.tall '1004154085 1252'

	t_epilog "${@}"
} #}}}

t_resend() { #{{{
	t_prolog "${@}"

	gm sub fwd1 body origb1 from 1 to 2 > "${MBOX}"
	gm sub fwd2 body origb2 from 1 to 1 >> "${MBOX}"

	#{{{ Base
	t_it() {
		</dev/null ${MAILX} ${ARGS} -Rf -Y ${1}' . "du <ex1@am.ple>"
		ec "1:$?/$^ERRNAME"; echoerr 1:done
		se fullnames escape=!
		'${1}' 1 "du , da <ex2@am.ple>"
		ec "2:$?/$^ERRNAME"; echoerr 2:done
		# Some errors
		se nofullnames ea=$expandaddr expandaddr=-all
		'${1}' ` "du <ex3@am.ple>"
		ec "3:$?/$^ERRNAME"; echoerr 3:done
		se expandaddr=$ea
		'${1}' ` ex4-nono@am.ple ex4@am.ple # the first is a non-match msglist
		ec "4:$?/$^ERRNAME"; echoerr 4:done
		'${1}' # TODO not yet possible b5 !.
		ec "5:$?/$^ERRNAME"; echoerr 5:done
		se expandaddr=$ea
		'${1}' 1 2 ex6@am.ple
		ec "6:$?/$^ERRNAME"; echoerr 6:done
		#' \
			"${MBOX}" > ./.tall 2>${EX}
		return ${?}
	}
	#}}}

	t_it resend
	ck 1 0 ./.tall '1461006932 1305' '1343911617 327'

	t_it Resend
	ck 3 0 ./.tall '3674535444 958' '1343911617 327'

	#{{{ *record*, *outfolder* (reuses $MBOX)
	${mkdir} .tfolder

	t_it() {
		</dev/null ${MAILX} ${ARGS} -Rf -Sescape=! -Sfolder=$(${pwd})/.tfolder -Y '#
		se record=.trec'${2}'; '${1}' 1 ex1@am.ple
		ec "1:$?/$^ERRNAME"; se record-resent; '${1}' 1 ex2@am.ple
		ec "2:$?/$^ERRNAME"; se outfolder norecord-resent; '${1}' 2 ex1@am.ple
		ec "3:$?/$^ERRNAME"; se record-resent; '${1}' 2 ex2@am.ple
		ec "4:$?/$^ERRNAME"
		#' \
			"${MBOX}" > ./.tall 2>${E0}
		ck_ex0 ${2}
		if [ ${#} -ne 3 ]; then
			cke0 ${2} - ./.tall '1711347390 992'
			ck ${3}-1 - ./.trec${2} '2840978700 249'
			ck ${3}-2 - ./.tfolder/.trec${2} '3219997964 229'
		else
			cke0 ${2} - ./.tall '1391418931 724'
			ck ${3}-1 - ./.trec${2} '473817710 182'
			ck ${3}-2 - ./.tfolder/.trec${2} '2174632404 162'
		fi
	}
	#}}}

	t_it resend 5 6 yes
	t_it Resend 7 8

	t_epilog "${@}"
} #}}}

t_message_id() { #{{{
	t_prolog "$@"

	#{{{
	<< '__EOT' $MAILX $ARGS > ./t1 2>$EX
uns stealthmua
m a1@a
~.
se hostname
m a2@a
~.
se hostname=ex
m a3@a
~.
se nohostname from=e@x
m a4@a
~.
se stealthmua
m a5@a
~.
se stealthmua=noagent
m a6@a
~.
se nostealthmua message-id-disable
m a7@a
~.
uns from message-id-disable
ec ===
se stealthmua=noagent from=e@x hostname=y
m b1@a
~.
se message-id=%
m b1@a
~.
se message-id=<%
m b2@a
~.
se message-id=<%>
m b3@a
~.
se message-id=%A
m b4_m1@a
~.
se message-id=%a
m b4@a
~.
se message-id=%d
m b5@d
~.
se message-id=%H
m b6@H
~.
se message-id=%h
m b7@h
~.
se message-id=%M
m b8@M
~.
se message-id=%m
m b9@m
~.
se message-id=%r
m b10@r
~.
se message-id=%r%r
m b11@rr
~.
se message-id=%S
m b12@S
~.
se message-id=%Y
m b13@Y
~.
se message-id=%%.%a.%d.%H.%h.%M.%m.%r.%S.%Y.%r
m b14@Y
~.
se message-id=%%.%A.%a.%d.%H.%h.%M.%m.%r.%S.%Y.%r.z
m b15@Y
~.
uns from
m b16@Y
~.
uns hostname
m b17@Y
~.
se from='e"j"a@x' hostname=z
m b18@Y
~.
__EOT
	#}}}
	ck 1 0 ./t1 '3399589268 4397' '1745374329 1650'

	t_epilog "$@"
} #}}}

t_date_tz() { #{{{
	t_prolog "$@"
	# (SOURCE_DATE_EPOCH is read-only: pass-in)

	__t() {
		s=$1
		shift
		i=1
		__t2() {
			SOURCE_DATE_EPOCH=$s TZ=UTC $MAILX $ARGS -s '' a@b </dev/null >> ./t$1 2>$E0
			ck_ex0 $1.$i-estat
			i=`add $i 1`
			SOURCE_DATE_EPOCH=$s TZ=Mexico/BajaSur $MAILX $ARGS -s '' a@b </dev/null >> ./t$1 2>>$E0
			ck_ex0 $1.$i-estat
			i=`add $i 1`
			SOURCE_DATE_EPOCH=$s TZ=Asia/Kolkata $MAILX $ARGS -s '' a@b </dev/null >> ./t$1 2>>$E0
			ck_ex0 $1.$i-estat
			i=`add $i 1`
		}
		__t2 $1
		s=`add $s 1`
		__t2 $1
		s=`add $s 1`
		__t2 $1
	}

	# UTC / Mexico / India
	__t 1767225599 1
	cke0 1 - ./t1 '2943886231 873'
	#$((1767225599 + 7*60*60))
	__t 1767250799 2
	cke0 2 - ./t2 '3744295477 873'
	#$((1767225599 - (5*60*60 + 30*60)))
	__t 1767205799 3
	cke0 3 - ./t3 '82785350 873'

	t_epilog "$@"
} #}}}
#}}}

# VFS {{{
t_copy() { #{{{
	t_prolog "${@}"

	gm sub Copy1 from 1 to 1 body 'Body1' > "${MBOX}"
	gm sub Copy2 from 1 to 1 body 'Body2' >> "${MBOX}"
	ck 1 - "${MBOX}" '137107341 324' # for flag test

	#{{{
	</dev/null ${MAILX} ${ARGS} -f -Y '#
	headers
	copy 10 .tf1
	ec "0:$?/$^ERRNAME"
	headers
	copy .tf1
	ec "1:$?/$^ERRNAME"
	headers
	copy .tf1 # no auto-advance
	ec "2:$?/$^ERRNAME"
	headers
	copy 2 .tf2
	ec "3:$?/$^ERRNAME"
	headers
	copy 1 2 .tf3
	ec "4:$?/$^ERRNAME"
	headers
	#' "${MBOX}" > ./.tall 2>${EX}
	#}}}
	ck_ex0 2

	ck 2-1 - ./.tall '2298930454 1134' '3989834342 80'
	ck 2-2 - ./.tf1 '686654461 334'
	ck 2-3 - ./.tf2 '1931512953 162'
	ck 2-4 - ./.tf3 '3642131968 344'

	if [ -z "${HONOURS_READONLY_NOT}" ]; then
		${chmod} 0444 .tf3
		</dev/null ${MAILX} ${ARGS} -f -Y '#
			copy 1 2 .tf3
			ec "5:$?/$^ERRNAME"' "${MBOX}" > ./.tall 2>${EX}
		ck 2-5 - ./.tall '1553358948 10' '2555077523 32'
	else
		t_echoskip '[!2-5:!READONLY-AWARE-FS/USER]'
	fi

	##
	ck 3 - "${MBOX}" '1477662071 346'

	#{{{
	t_it() {
		gm sub Copy1 from 1 to 1 body 'Body1' > "${MBOX}"
		gm sub Copy2 from 1 to 1 body 'Body2' >> "${MBOX}"
		gm sub Copy3 from ex@am.ple to 1 body 'Body3' >> "${MBOX}"
		ck ${1} - "${MBOX}" '2667292819 473' # for flag test

		</dev/null ${MAILX} ${ARGS} -f -Y "${3}"'
		'"${2}"'
		Copy
		ec "1:$?/$^ERRNAME"
		'"${2}"'
		Copy
		ec "2:$?/$^ERRNAME"
		'"${2}"'
		Copy 2
		ec "3:$?/$^ERRNAME"
		'"${2}"'
		Copy 3
		ec "4:$?/$^ERRNAME"
		'"${2}"'
		Copy *
		ec "5:$?/$^ERRNAME"
		'"${2}"'
		#' \
			"${MBOX}" > ./.tall 2>${E0}
		return ${?}
	}
	#}}}

	t_it 5 headers '#'
	ck_ex0 5-1
	echo * > ./.tlst
	cke0 5-2 - ./.tlst '1058655452 9'
	ck 5-3 - ./.tall '3307461568 1640'
	ck 5-4 - ./from1 '1031912635 999'
	ck 5-5 - ./ex '2400630246 149'
	${rm} -f ./.tlst ./.tall ./from1 ./ex

	${mkdir} .tfolder
	t_it 6 '#' 'set outfolder folder='"$(${pwd})"'/.tfolder'
	ck_ex0 6-1
	echo * .tfolder/* > ./.tlst
	cke0 6-2 - ./.tlst '1865898363 29'
	ck 6-3 - ./.tall '1497580953 200'
	ck 6-4 - .tfolder/from1 '1031912635 999'
	ck 6-5 - .tfolder/ex '2400630246 149'

	#{{{
	t__x2_msg > ./.tmbox

	t_it() {
		<< '__EOT' ${MAILX} ${ARGS} -Sarg="${1}" -Rf ./.tmbox > ./.tall 2>${E0}
eval "$arg"
ec "1:$?/$^ERRNAME"
headerpick save retain cc date from subject to
eval "$arg"
ec "2:$?/$^ERRNAME"
unheaderpick save retain *
eval "$arg"
ec "3:$?/$^ERRNAME"
headerpick save ignore status in-reply-to
eval "$arg"
ec "4:$?/$^ERRNAME"
__EOT
		return ${?}
	}
	#}}}

	t_it 'copy ./.tout'
	ck_ex0 7-estat
	cke0 7-1 - ./.tall '2690657141 144'
	ck 7-2 - ./.tout '2447734879 1316'

	t_it Copy
	ck_ex0 8-estat
	echo * > ./.tlst
	cke0 8-1 - ./.tall '1044700686 136'
	ck 8-2 - ./mr2 '2447734879 1316'
	ck 8-3 - ./.tlst '3190056903 4'

	t_epilog "${@}"
} #}}}

t_save() { #{{{
	t_prolog "${@}"

	gm sub Save1 from 1 to 1 body 'Body1' > "${MBOX}"
	gm sub Save2 from 1 to 1 body 'Body2' >> "${MBOX}"
	ck 1 - "${MBOX}" '3634443864 324' # for flag test

	#{{{
	</dev/null ${MAILX} ${ARGS} -f -Y '#
	headers
	save 10 .tf1
	ec "0:$?/$^ERRNAME"
	headers
	save .tf1
	ec "1:$?/$^ERRNAME"
	headers
	save .tf1 # no auto-advance
	ec "2:$?/$^ERRNAME"
	headers
	save 2 .tf2
	ec "3:$?/$^ERRNAME"
	headers
	save 1 2 .tf3
	ec "4:$?/$^ERRNAME"
	headers
	#' "${MBOX}" > ./.tall 2>${EX}
	#}}}
	ck_ex0 2

	ck 2-1 - ./.tall '1574744881 1134' '720724138 80'
	ck 2-2 - ./.tf1 '2435434321 334'
	ck 2-3 - ./.tf2 '920652966 162'
	ck 2-4 - ./.tf3 '970407001 344'

	if [ -z "${HONOURS_READONLY_NOT}" ]; then
		${chmod} 0444 .tf3
		</dev/null ${MAILX} ${ARGS} -f -Y '#
			save 1 2 .tf3
			ec "5:$?/$^ERRNAME"
			#' "${MBOX}" > ./.tall 2>${EX}
		ck 2-5 - ./.tall '1553358948 10' '2555077523 32'
	else
		t_echoskip '[!2-5:!READONLY-AWARE-FS/USER]'
	fi

	##
	ck 3 - "${MBOX}" '1219692400 346'

	#{{{
	t_it() {
		gm sub Save1 from 1 to 1 body 'Body1' > "${MBOX}"
		gm sub Save2 from 1 to 1 body 'Body2' >> "${MBOX}"
		gm sub Save3 from ex@am.ple to 1 body 'Body3' >> "${MBOX}"
		ck ${1} - "${MBOX}" '1391391227 473' # for flag test

		</dev/null ${MAILX} ${ARGS} -f -Y "${3}"'
		'"${2}"'
		Save
		ec "1:$?/$^ERRNAME"
		'"${2}"'
		Save
		ec "2:$?/$^ERRNAME"
		'"${2}"'
		Save 2
		ec "3:$?/$^ERRNAME"
		'"${2}"'
		Save 3
		ec "4:$?/$^ERRNAME"
		'"${2}"'
		Save *
		ec "5:$?/$^ERRNAME"
		'"${2}"'
		#' \
			"${MBOX}" > ./.tall 2>${E0}
		return ${?}
	}
	#}}}

	t_it 5 headers '#'
	ck_ex0 5-1
	echo * > ./.tlst
	cke0 5-2 - ./.tlst '1058655452 9'
	ck 5-3 - ./.tall '3851321887 1640'
	ck 5-4 - ./from1 '1462882526 999'
	ck 5-5 - ./ex '2153575326 149'
	${rm} -f ./.tlst ./.tall ./from1 ./ex

	$mkdir .tfolder
	t_it 6 '#' 'set outfolder folder='"$($pwd)"'/.tfolder'
	ck_ex0 6-1
	echo * .tfolder/* > ./.tlst
	cke0 6-2 - ./.tlst '1865898363 29'
	ck 6-3 - ./.tall '1497580953 200'
	ck 6-4 - .tfolder/from1 '1462882526 999'
	ck 6-5 - .tfolder/ex '2153575326 149'

	#{{{
	t_it() {
		t__x2_msg > ./.tmbox
		ck ${1} - ./.tmbox '561523988 397'

		a='-Rf'
		[ ${#} -gt 2 ] && a='-S MBOX=./.tmboxx'
		[ ${#} -gt 3 ] && a="${a}"' -S inbox=./.tmbox -Snohold -Snokeep -Snokeepsave'
		<< '__EOT' ${MAILX} ${ARGS} -Sarg="${2}" -f ${a} ./.tmbox > ./.tall 2>${E0}
headers
eval "$arg"
ec "1:$?/$^ERRNAME"
headers
headerpick save retain cc date from subject to
eval "$arg"
ec "2:$?/$^ERRNAME"
unheaderpick save retain *
eval "$arg"
ec "3:$?/$^ERRNAME"
headerpick save ignore status in-reply-to
eval "$arg"
ec "4:$?/$^ERRNAME"
__EOT
		return ${?}
	}
	#}}}

	t_it 7 'save ./.tout'
	ck_ex0 7-estat
	cke0 7-1 - ./.tall '3182427098 304'
	ck 7-2 - ./.tout '2447734879 1316'
	ck 7-3 - ./.tmbox '561523988 397'

	t_it 8 Save
	ck_ex0 8-estat
	echo * > ./.tlst
	cke0 8-1 - ./.tall '2109832180 296'
	ck 8-2 - ./mr2 '2447734879 1316'
	ck 8-3 - ./.tlst '3190056903 4'
	ck 8-3 - ./.tmbox '561523988 397'

	# saves in $MBOX without argument
	t_it 9 save yes
	ck_ex0 9-estat
	ck 9-1 - ./.tall '2516783822 312'
	ck 9-2 - ./.tmboxx '2447734879 1316'
	ck 9-3 - ./.tmbox '561523988 397'

	# and deletes if editing a primary mailbox
	${rm} -f ./.tmboxx
	t_it 10 save yes yes
	ck_ex0 10-estat
	ck 10-1 - ./.tall '2516783822 312'
	ck 10-2 - ./.tmboxx '2447734879 1316'
	[ -f ./.tmbox ]; ck_exx 10-3

	t_epilog "${@}"
} #}}}

t_move() { #{{{
	t_prolog "${@}"

	gm sub Move1 from 1 to 1 body 'Body1' > "${MBOX}"
	gm sub Move2 from 1 to 1 body 'Body2' >> "${MBOX}"
	ck 1 - "${MBOX}" '2967134193 324' # for flag test

	#{{{
	</dev/null ${MAILX} ${ARGS} -f -Y '#
	headers
	move 10 .tf1
	ec "0:$?/$^ERRNAME"
	headers
	move .tf1
	ec "1:$?/$^ERRNAME"
	headers
	move 2 .tf2
	ec "2:$?/$^ERRNAME"
	headers
	#' "${MBOX}" > ./.tall 2>${EX}
	#}}}
	ck_ex0 2

	ck 2-1 - ./.tall '1731611253 505' '306996652 123'
	ck 2-2 - ./.tf1 '1473857906 162'
	ck 2-3 - ./.tf2 '331229810 162'

	if [ -z "${HONOURS_READONLY_NOT}" ]; then
		${chmod} 0444 .tf2
		</dev/null ${MAILX} ${ARGS} -f -Y '#
			move 1 .tf2
			ec "3:$?/$^ERRNAME"
			#' -R ./.tf1 > ./.tall 2>${EX}
		ck 2-4 - ./.tall '1090472814 10' '417055732 32'
	else
		t_echoskip '[!2-4:!READONLY-AWARE-FS/USER]'
	fi

	##
	ck0 3 - "${MBOX}"

	#{{{
	t_it() {
		gm sub Move1 from 1 to 1 body 'Body1' > "${MBOX}"
		gm sub Move2 from 1 to 1 body 'Body2' >> "${MBOX}"
		gm sub Move3 from ex@am.ple to 1 body 'Body3' >> "${MBOX}"
		ck ${1} - "${MBOX}" '2826896131 473' # for flag test

		</dev/null ${MAILX} ${ARGS} -f -Y "${3}"'
		'"${2}"'
		Move
		ec "1:$?/$^ERRNAME"
		'"${2}"'
		Move 2
		ec "2:$?/$^ERRNAME"
		'"${2}"'
		Move 3
		ec "3:$?/$^ERRNAME"
		'"${2}"'
		undelete *
		ec "4:$?/$^ERRNAME"
		'"${2}"'
		Move *
		ec "5:$?/$^ERRNAME"
		'"${2}"'
		#' \
			"${MBOX}" > ./.tall 2>${EX}
		return ${?}
	}
	#}}}

	t_it 5 headers '#'
	ck_ex0 5-1
	echo * > ./.tlst
	ck 5-2 - ./.tlst '1058655452 9'
	ck 5-3 - ./.tall '593556983 894' '1383646464 86'
	ck 5-5 - ./from1 '3719268580 827'
	ck 5-6 - ./ex '4262925856 149'
	${rm} -f ./.tlst ./.tall ./from1 ./ex

	${mkdir} .tfolder
	t_it 6 '#' 'set outfolder folder='"$(${pwd})"'/.tfolder'
	ck_ex0 6-1
	echo * .tfolder/* > ./.tlst
	ck 6-2 - ./.tlst '1865898363 29'
	ck 6-3 - ./.tall '2269450259 174'
	ck 6-4 - .tfolder/from1 '3719268580 827'
	ck 6-5 - .tfolder/ex '4262925856 149'

	#{{{
	t__x2_msg > ./.tmbox

	t_it() {
		<< '__EOT' ${MAILX} ${ARGS} -Sarg="${1}" -Rf ./.tmbox > ./.tall 2>${E0}
eval "$arg"
ec "1:$?/$^ERRNAME"
headerpick save retain cc date from subject to
eval "$arg"
ec "2:$?/$^ERRNAME"
unheaderpick save retain *
eval "$arg"
ec "3:$?/$^ERRNAME"
headerpick save ignore status in-reply-to
eval "$arg"
ec "4:$?/$^ERRNAME"
__EOT
		return ${?}
	}
	#}}}

	t_it 'move ./.tout'
	ck_ex0 7-estat
	cke0 7-1 - ./.tall '2690657141 144'
	ck 7-2 - ./.tout '2447734879 1316'

	t_it Move
	ck_ex0 8-estat
	echo * > ./.tlst
	cke0 8-1 - ./.tall '1044700686 136'
	ck 8-2 - ./mr2 '2447734879 1316'
	ck 8-3 - ./.tlst '3190056903 4'

	t_epilog "${@}"
} #}}}

t_mbox() { #{{{
	t_prolog "$@"

	# From_ quoting <> *mime-encoding* {{{
	$cat <<'_EOT' | $MAILX $ARGS -Sescape=! -Smta=test://tenc-1 -R >$E0 2>&1
se mime-encoding=qp
mail e@x.y
!s S1.1
From steffen Mon Nov 24 22:10:35 2025
!.
se mime-encoding=8b
mail e@x.y
!s S1.2
From steffen Mon Nov 24 22:21:23 2025
!.
se mime-encoding=b64
mail e@x.y
!s S1.3
From steffen Mon Nov 24 22:21:49 2025
!.
se mime-encoding=qp
mail e@x.y
!s S2.1
From a
!.
se mime-encoding=8b
mail e@x.y
!s S2.2
From a
!.
se mime-encoding=b64
mail e@x.y
!s S2.3
From a
!.
se mime-encoding=qp
mail e@x.y
!s S3.1
From 
!.
se mime-encoding=8b
mail e@x.y
!s S3.2
From 
!.
se mime-encoding=b64
mail e@x.y
!s S3.3
From 
!.
se mime-encoding=qp
mail e@x.y
!s S4.1
From
!.
se mime-encoding=8b
mail e@x.y
!s S4.2
From
!.
se mime-encoding=b64
mail e@x.y
!s S4.3
From
!.
se mime-encoding=qp
mail e@x.y
!s S5.1
Fro
!.
se mime-encoding=8b
mail e@x.y
!s S5.2
Fro
!.
se mime-encoding=b64
mail e@x.y
!s S5.3
Fro
!.
se mime-encoding=qp
mail e@x.y
!s S6.1

From b
!.
se mime-encoding=8b
mail e@x.y
!s S6.2

From b
!.
se mime-encoding=b64
mail e@x.y
!s S6.3

From c
!.
_EOT
	#}}}
	cke0 enc-1 0 ./tenc-1 '2077195143 3097'

	(
		i=1
		while [ $i -lt 113 ]; do
			printf 'm file://%s\n~s Subject %s\nHello %s!\n~.\n' "$MBOX" "$i" "$i"
			i=$(add $i 1)
		done
	) | $MAILX $ARGS > $E0 2>&1
	cke0 1 0 "$MBOX" '1785801373 13336'

	printf 'File "%s"\ncopy * "%s"\nFile "%s"\nfrom*' "${MBOX}" .tmbox1 .tmbox1 |
		$MAILX $ARGS -Sshowlast > .tall 2>$E0
	cke0 2 0 .tall '3467540956 8991'

	printf 'File "%s"\ncopy * "file://%s"\nFile "file://%s"\nfrom*' "$MBOX" .tmbox2 .tmbox2 |
		$MAILX $ARGS -Sshowlast > .tall 2>$E0
	cke0 3 0 .tall '2410946529 8998'

	# copy only the odd (but the first), move the even
	(
		printf 'File "file://%s"\ncopy ' .tmbox2
		i=1
		while [ $i -lt 113 ]; do
			printf '%s ' "$i"
			i=$(add $i 2)
		done
		printf 'file://%s\nFile "file://%s"\nfrom*' .tmbox3 .tmbox3
	) | $MAILX $ARGS -Sshowlast > .tall 2>$E0
	cke0 4 0 .tmbox3 '2554734733 6666'
	ck 5 - .tall '2062382804 4517'
	# ...
	(
		printf 'file "file://%s"\nmove ' .tmbox2
		i=2
		while [ $i -lt 113 ]; do
			printf '%s ' "$i"
			i=$(add $i 2)
		done
		printf 'file://%s\nFile "file://%s"\nfrom*\nFile "file://%s"\nfrom*' .tmbox3 .tmbox3 .tmbox2
	) | $MAILX $ARGS -Sshowlast > .tall 2>$E0
	cke0 6 0 .tmbox3 '1429216753 13336'
	$sed 2d < .tall > .tallx
	ck 7 - .tallx '169518319 13477'

	# Invalid MBOXes (after [f4db93b3])
	echo > .tinvmbox
	echo 'copy 1 ./.tinvmbox' | $MAILX $ARGS -Rf "$MBOX" > .tall 2>$E0
	cke0 8 0 .tinvmbox '2848412822 118'
	ck 9 - ./.tall '1565535673 31'

	echo ' ' > .tinvmbox
	echo 'copy 1 ./.tinvmbox' | $MAILX $ARGS -Rf "$MBOX" > .tall 2>$E0
	cke0 10 0 .tinvmbox '624770486 120'
	ck 11 - ./.tall '1565535673 31'

	{ echo; echo; } > .tinvmbox # (not invalid)
	echo 'copy 1 ./.tinvmbox' | $MAILX $ARGS -Rf "$MBOX" > .tall 2>$E0
	cke0 12 0 .tinvmbox '1485640875 119'
	ck 13 - ./.tall '1565535673 31'

	# *mbox-rfc4155*, plus
	$cat <<'_EOT' > ./.tinv1
 

From MAILER-DAEMON-1 Wed Oct  2 01:50:07 1996
Date: Wed, 02 Oct 1996 01:50:07 +0000
To:
Subject: Bad bad message 1

From me to you, blinde Kuh!

From MAILER-DAEMON-2 Wed Oct  2 01:50:07 1996
Date: Wed, 02 Oct 1996 01:50:07 +0000
To:
Subject: Bad bad message 2

From me to you, blindes Kalb!
_EOT
	$cp ./.tinv1 ./.tinv2

	<< '__EOT' $MAILX $ARGS > .tall 2>$E0
define mboxfix {
	\local set mbox-rfc4155; \File "$1"; \eval copy * "$2"
}
call mboxfix ./.tinv1 ./.tok
__EOT
	ck_ex0 14-estat
	$cat ./.tinv1 ./.tok >> .tall
	cke0 14 - ./.tall '685885983 588'

	<< '__EOT' $MAILX $ARGS >./t15 2>$EX
file ./.tinv1 # ^From not repaired, but missing trailing NL is
File ./.tok # Just move away to nowhere
set mbox-rfc4155
file ./.tinv2 # Fully repaired
File ./.tok
__EOT
	ck_ex0 15-estat
	# Almost EQ since [Auto-fix when MBOX had From_ errors on read (Dr. Werner Fink).]
	ck 15 - ./t15 '1370453225 32' '3026968080 490'
	ck 15-1 - ./.tinv1 '4026377396 312'
	ck 15-2 - ./.tinv2 '4151504442 314'

	# *mbox-fcc-and-pcc*
	$cat > ./.ttmpl <<'_EOT'
Fcc: ./.tfcc1
Bcc: | cat >> ./.tpcc1
Fcc:	 	 	./.tfcc2	 	 	 
Subject: fcc and pcc, and *mbox-fcc-and-pcc*

one line body
_EOT

	< ./.ttmpl $MAILX $ARGS -t > "$MBOX" 2>$E0
	ck0e0 16 0 "${MBOX}"
	ck 17 - ./.tfcc1 '2301294938 148'
	ck 18 - ./.tfcc2 '2301294938 148'
	ck 19 - ./.tpcc1 '2301294938 148'

	< ./.ttmpl $MAILX $ARGS -t -Snombox-fcc-and-pcc > "$MBOX" 2>$E0
	ck0e0 20 0 "$MBOX"
	ck 21 - ./.tfcc1 '3629108107 98'
	ck 22 - ./.tfcc2 '3629108107 98'
	ck 23 - ./.tpcc1 '2373220256 246'

	# More invalid: since in "copy * X" messages will be copied in `sort' order,
	# reordering may happen, and before ([f5db11fe] (a_cwrite_save1(): FIX:
	# ensure pre-v15 MBOX separation "in between" messages.., 2019-08-07) that
	# could still have created invalid MBOX files!
	#{{{
	$cat <<'_EOT' > ./.tinv1
 

From MAILER-DAEMON-4 Sun Oct  4 01:50:07 1998
Date: Sun, 04 Oct 1998 01:50:07 +0000
Subject: h4

B4

From MAILER-DAEMON-0 Fri Oct 28 21:02:21 2147483649
Date: Nix, 01 Oct BAD 01:50:07 +0000
Subject: hinvalid

BINV

From MAILER-DAEMON-3 Fri Oct  3 01:50:07 1997
Date: Fri, 03 Oct 1997 01:50:07 +0000
Subject: h3

B3

From MAILER-DAEMON-1 Sun Oct  1 01:50:07 1995
Date: Sun, 01 Oct 1995 01:50:07 +0000
Subject:h1

B1


From MAILER-DAEMON-2 Wed Oct  2 01:50:07 1996
Date: Wed, 02 Oct 1996 01:50:07 +0000
Subject: h2

b2
_EOT

	<< '__EOT' $MAILX $ARGS >./t24 2>$EX
File ./.tinv1
sort date
remove ./.tinv2
copy * ./.tinv2
file ./.tinv1
__EOT
	#}}}
	ck 24 0 ./t24 '3398158582 44' '2914397295 980'
	ck 25-1 - ./.tinv2 '853754737 510'
	ck 25-2 - ./.tinv1 '104184185 560'

	#{{{ More corner cases
	$cat <<'_EOT' > ./t26.mbox
Leading text, what to do with it?

From MAILER-DAEMON-nono-0 Wed Oct  2 01:50:07 1996

This is a body, but not a valid message

From MAILER-DAEMON-2 Wed Oct  2 01:50:07 1996
ToMakeItHappen: header

From MAILER-DAEMON-nono-1 Wed Oct  2 01:50:07 1996

This is a body, but not a valid message, 2

From MAILER-DAEMON-4 Wed Oct  2 01:50:07 1996
One: header

From MAILER-DAEMON-nono-2 Wed Oct  2 01:50:07 1996

From MAILER-DAEMON-nono-3 Wed Oct  2 01:50:07 1996

From MAILER-DAEMON-nono-4 Wed Oct  2 01:50:07 1996

And do foolish things

From MAILER-DAEMON-6 Wed Oct  2 01:50:07 1996
One: two
three
_EOT
	#}}}
	$MAILX $ARGS -Rf \
		-Y 'headers;echo 1;show 1;echo 2;show 2;echo 3;show 3;echo 4' \
		-Y 'copy * ./t27' \
		-Y 'copy 1 ./t28' \
		./t26.mbox > ./t26 2>$EX
	ck 26 0 ./t26 '2704463768 1203' '3620168105 2175'
	ck 27 - ./t27 '3764405655 487'
	ck 28 - ./t28 '2228574283 184'

	t_epilog "$@"
} #}}}

t_maildir() { #{{{
	t_prolog "$@"

	if have_feat maildir; then :; else
		t_echoskip '[!MAILDIR]'
		t_epilog "$@"
		return
	fi

	(
		i=0
		while [ $i -lt 112 ]; do
			printf 'm file://%s\n~s Subject %s\nHello %s!\n~.\n' "$MBOX" "$i" "$i"
			i=$(add $i 1)
		done
	) | $MAILX $ARGS > $E0 2>&1
	cke0 1 0 "$MBOX" '2366902811 13332'

	<< '__EOT' $MAILX $ARGS -Sarg="$MBOX" -Snewfolders=maildir -Sshowlast > .tlst 2>$E0
eval File "$arg"
copy * .tmdir1
File .tmdir1
from*
__EOT
	cke0 2 0 .tlst '3442251309 8991'
	[ -d .tmdir1 ] && [ -d .tmdir1/tmp ] && [ -d .tmdir1/new ] && [ -d .tmdir1/cur ]
	ck_ex0 2-isdircpl $?

	<< '__EOT' $MAILX $ARGS -Sarg="$MBOX" -Sshowlast > .tlst 2>$E0
File "$arg"
copy * maildir://.tmdir2
File maildir://.tmdir2
from*
__EOT
	cke0 3 0 .tlst '3524806062 9001'

	<< '__EOT' $MAILX $ARGS -Sshowlast > .tlst 2>$E0
File maildir://.tmdir2
copy * file://.tmbox1
File file://.tmbox1
from*
__EOT
	cke0 4 0 .tmbox1 '4096198846 12772'
	ck 5 - .tlst '1262452287 8998'

	# only the odd (even)
	(
		printf 'File "maildir://%s"\ncopy ' .tmdir2
		i=0
		while [ $i -lt 112 ]; do
			j=$(modulo $i 2)
			[ $j -eq 1 ] && printf '%s ' "$i"
			i=$(add $i 1)
		done
		printf ' file://%s\nFile file://%s\nfrom*' .tmbox2 .tmbox2
	) | $MAILX $ARGS -Sshowlast > .tlst 2>$E0
	cke0 6 0 .tmbox2 '4228337024 6386'
	ck 7 - .tlst '2078821439 4517'
	# ...
	(
		printf 'file maildir://%s\nmove ' .tmdir2
		i=0
		while [ $i -lt 112 ]; do
			j=$(modulo $i 2)
			[ $j -eq 0 ] && [ $i -ne 0 ] && printf '%s ' "$i"
			i=$(add $i 1)
		done
		printf 'file://%s\nFile file://%s\nfrom*\nFile maildir://%s\nfrom*' .tmbox2 .tmbox2 .tmdir2
	) | $MAILX $ARGS -Sshowlast > .tlst 2>$E0
	cke0 8 0 .tmbox2 '978751761 12656'
	$sed 2d < .tlst > .tlstx
	ck 9 - .tlstx '2172297531 13477'

	# More invalid: since in "copy * X" messages will be copied in `sort' order,
	# reordering may happen, and before ([f5db11fe] (a_cwrite_save1(): FIX:
	# ensure pre-v15 MBOX separation "in between" messages.., 2019-08-07) that
	# could still have created invalid MBOX files!
	#{{{
	$cat <<'_EOT' > ./.tinv1
		 

From MAILER-DAEMON-4 Sun Oct  4 01:50:07 1998
Date: Sun, 04 Oct 1998 01:50:07 +0000
Subject: h4

B4

From MAILER-DAEMON-0 Fri Oct 28 21:02:21 2147483649
Date: Nix, 01 Oct BAD 01:50:07 +0000
Subject: hinvalid

BINV

From MAILER-DAEMON-3 Fri Oct  3 01:50:07 1997
Date: Fri, 03 Oct 1997 01:50:07 +0000
Subject: h3

B3

From MAILER-DAEMON-1 Sun Oct  1 01:50:07 1995
Date: Sun, 01 Oct 1995 01:50:07 +0000
Subject:h1

B1


From MAILER-DAEMON-2 Wed Oct  2 01:50:07 1996
Date: Wed, 02 Oct 1996 01:50:07 +0000
Subject: h2

b2
_EOT

	<< '__EOT' $MAILX $ARGS -Scat="$cat" >./.t10 2>$EX
File ./.tinv1
sort date
copy * maildir://./.tmdir10
eval !{ for f in ./.tmdir10/new/*\; do echo ===\; "$cat" \$f\; done\; } > ./.t11
File ./.tmdir10
sort date
copy * ./.t10warp
__EOT
	#}}}
	# Note that substdate() fixes all but one From_ line to $SOURCE_DATE_EPOCH!
	ck 10 - ./.t10 '3358647049 70' '3026968080 490'
	ck 10-warp 0 ./.t10warp '3551111321 502'
	ck 11 - ./.t11 '642719592 302'

	#
	$mkdir .z .z/cur .z/new .z/tmp
	printf '' > .z/new/844221007.M13P13108.reproducible_build:2,s
	printf '\n' > .z/new/844221007.M12P13108.reproducible_build:2,s
	printf 'a\n' > .z/new/844221007.M11P13108.reproducible_build:2,s
	printf 'From MAILER-DAEMON-0 Sat Apr 24 21:54:00 2021\n\nb\n' > .z/new/844221007.M10P13108.reproducible_build:2,s
	</dev/null $MAILX $ARGS -Rf \
		-Y 'h;echo 1;p 1;echo 2;p2;echo 3;p3;echo 4;p4' \
		-Y 'copy * maildir://./.z2' \
		-Y 'File ./.z2' \
		-Y 'h;echo 1;p 1;echo 2;p2;echo 3;p3;echo 4;p4' \
		./.z > t12 2>$EX
	ck_ex0 12-estat
	$sed -e '/^reproducible_build: Not a header line/d' < $EX > $E0
	cke0 12 0 ./t12 '3236247792 1567'

	t_epilog "$@"
} #}}}

t_eml_and_stdin_pipe() { #{{{
	t_prolog "${@}"

	gm from pipe-committee sub stdin > ./t.mbox
	${sed} 1d < ./t.mbox > ./t.eml

	ck 1 0 ./t.mbox '1038043487 130'
	ck 2 0 ./t.eml '2467547934 81'

	#
	<./t.mbox ${MAILX} ${ARGS} -Y 'p;x' -Serrexit -Rf - >./t3 2>${E0}
	cke0 3 0 ./t3 '3232332927 182'

	<./t.mbox ${MAILX} ${ARGS} -Y 'p;x' -Serrexit -Rf mbox://- >./t4 2>${E0}
	cke0 4 0 ./t4 '3232332927 182'

	${cat} ./t.mbox | ${MAILX} ${ARGS} -Y 'p;x' -Serrexit -Rf - >./t5 2>${E0}
	cke0 5 0 ./t5 '3232332927 182'

	${cat} ./t.mbox | ${MAILX} ${ARGS} -Y 'p;x' -Serrexit -Rf mbox://- >./t6 2>${E0}
	cke0 6 0 ./t6 '3232332927 182'

	#
	<./t.eml ${MAILX} ${ARGS} -Y 'p;x' -Serrexit -Rf - >./t7 2>${E0}
	cke0 7 0 ./t7 '3085605104 210'

	<./t.eml ${MAILX} ${ARGS} -Y 'p;x' -Serrexit -Rf eml://- >./t8 2>${E0}
	cke0 8 0 ./t8 '269911796 177'

	${cat} ./t.eml | ${MAILX} ${ARGS} -Y 'p;x' -Serrexit -Rf - >./t9 2>${E0}
	cke0 9 0 ./t9 '3085605104 210'

	${cat} ./t.eml | ${MAILX} ${ARGS} -Y 'p;x' -Serrexit -Rf eml://- >./t10 2>${E0}
	cke0 10 0 ./t10 '269911796 177'

	# EX_NOPERM
	<./t.mbox ${MAILX} ${ARGS} -f - >${E0} 2>${EX}
	ck0 11 77 ${E0} '508762883 63'

	<./t.eml ${MAILX} ${ARGS} -f eml://- >${E0} 2>${EX}
	ck0 12 77 ${E0} '3267665338 77'

	# The big nothing
	echo A | ${MAILX} ${ARGS} -Y 'p;x' -Rf eml://- >./t13 2>${E0}
	cke0 13 0 ./t13 '1897903061 97'

	echo | ${MAILX} ${ARGS} -Y 'p;x' -Rf eml://- >./t14 2>${E0}
	cke0 14 0 ./t14 '1336432318 96'

	</dev/null ${MAILX} ${ARGS} -Y 'p;x' -Rf eml://- >./t15 2>${E0}
	cke0 15 0 ./t15 '2143650081 96'

	t_epilog "${@}"
} #}}}

t_write() { # c'mon {{{
	t_prolog "$@"

	gpm from c@y sub s2 > ./t.mbox
	gpmx from c@z sub s2 >> ./t.mbox
	ck 1 0 ./t.mbox '1534223436 653'

	## TODO `write' behavior is a total mess (especially non-interactively)
	</dev/null $MAILX $ARGS -Y '
h
write 1 ./t3
h
write 2 t4
h
x' -Rf ./t.mbox >./t2 2>$E0
	cke0 2 0 ./t2 '2922586275 538'
	ck 3 - ./t3 '2203469094 5'
	ck 4 - ./t4 '4294967295 0'
	ck 5 - ./t4#1.1.1#text.plain '2203469094 5'
	ck 6 - ./t4#1.1.2#text.html '3346083714 35'

	# xxx more tests for now in t_iconv_mbyte_base64() and t_binary_mainbody()

	t_epilog "$@"
} #}}}

t_pipe() { # c'mon {{{
	t_prolog "$@"

	gpm from c@y sub s2 > ./t.mbox
	gpmx from c@z sub s3 >> ./t.mbox
	ck 1 0 ./t.mbox '3664267251 653'

	{ echo '#'$SHELL; echo $cat; } > t2.sh
	$chmod 0755 t2.sh

	</dev/null $MAILX $ARGS -Y '
headerpick type ignore mime-version content-type content-transfer-encoding
| "./t2.sh > ./t2.1"
ec $?/$!
pipe "./t2.sh > ./t2.2"
ec $?/$!
Pipe "./t2.sh > ./t2.3"
ec $?/$!
#
|
ec $?/$!
pipe
ec $?/$!
Pipe
ec $?/$!
#
se cmd="./t2.sh > ./t2.4"
|
ec $?/$!
se cmd="./t2.sh > ./t2.5"
pipe
ec $?/$!
se cmd="./t2.sh > ./t2.6"
Pipe
ec $?/$!
#
se cmd="./t2.sh > ./t2.7"
| 2 ""
ec $?/$!
se cmd="./t2.sh > ./t2.8"
pipe 2 ""
ec $?/$!
se cmd="./t2.sh > ./t2.9"
Pipe 2 ""
ec $?/$!
#
se page cmd="./t2.sh > ./t2.10"
| * ""
ec $?/$!
se cmd="./t2.sh > ./t2.11"
pipe * ""
ec $?/$!
se cmd="./t2.sh > ./t2.12"
Pipe * ""
ec $?/$!
x' -Rf ./t.mbox >./t2 2>$EX
	ck 2 0 ./t2 '1400919904 769' '1360047456 147'
	ck 2.1 - ./t2.1 '2038827445 168'
	ck 2.2 - ./t2.2 '2038827445 168'
	ck 2.3 - ./t2.3 '2347680411 126'
	ck 2.4 - ./t2.4 '2038827445 168'
	ck 2.5 - ./t2.5 '2038827445 168'
	ck 2.6 - ./t2.6 '2347680411 126'
	ck 2.7 - ./t2.7 '61354989 348'
	ck 2.8 - ./t2.8 '61354989 348'
	ck 2.9 - ./t2.9 '3225520687 547'
	ck 2.10 - ./t2.10 '4136014224 518'
	ck 2.11 - ./t2.11 '4136014224 518'
	ck 2.12 - ./t2.12 '274250061 675'

	t_epilog "$@"
} #}}}
#}}}

# MIME and RFC basics {{{
t_mime_if_not_ascii() { #{{{
	t_prolog "${@}"

	cs=-Scharset-7bit=ISO-8859-15

	# empty body
	</dev/null ${MAILX} ${ARGS} -s sub u@h > ./t.mbox 2>${E0}
	cke0 1 0 ./t.mbox '2038635766 110'

	</dev/null ${MAILX} ${ARGS} $cs -s sub u@h > ./t.mbox 2>${E0}
	cke0 2 0 ./t.mbox '2397967228 146'

	# body
	</dev/null ${MAILX} ${ARGS} $cs -Y body u@h > ./t.mbox 2>${E0}
	cke0 3 0 ./t.mbox '324720182 168'

	</dev/null ${MAILX} ${ARGS} $cs -s sub -Y body u@h > ./t.mbox 2>${E0}
	cke0 4 0 ./t.mbox '3408344661 199'

	# empty attach
	> ./tea
	echo a > ./tnea

	</dev/null ${MAILX} ${ARGS} -a ./tea u@h > ./t.mbox 2>${EX}
	ck att1-0 0 ./t.mbox '496266484 434' '3597477661 59'

	</dev/null ${MAILX} ${ARGS} $cs -a ./tea u@h > ./t.mbox 2>${EX}
	ck att1-1 0 ./t.mbox '2379574072 449' '3597477661 59'

	</dev/null ${MAILX} ${ARGS} -a ./tnea u@h > ./t.mbox 2>${EX}
	ck att1-2 0 ./t.mbox '3361798369 437' '3597477661 59'

	</dev/null ${MAILX} ${ARGS} $cs -a ./tnea u@h > ./t.mbox 2>${EX}
	ck att1-3 0 ./t.mbox '395586537 452' '3597477661 59'

	</dev/null ${MAILX} ${ARGS} -ssub -a ./tea u@h > ./t.mbox 2>${E0}
	cke0 att2-0 0 ./t.mbox '2446281266 447'

	</dev/null ${MAILX} ${ARGS} $cs -ssub -a ./tea u@h > ./t.mbox 2>${E0}
	cke0 att2-1 0 ./t.mbox '4200997258 480'

	</dev/null ${MAILX} ${ARGS} -ssub -a ./tnea u@h > ./t.mbox 2>${E0}
	cke0 att2-2 0 ./t.mbox '2934645186 450'

	</dev/null ${MAILX} ${ARGS} $cs -ssub -a ./tnea u@h > ./t.mbox 2>${E0}
	cke0 att2-3 0 ./t.mbox '1991686029 483'

	t_epilog "${@}"
} #}}}

t_mime_encoding() { #{{{
	t_prolog "$@"

	echo 'From ' | $MAILX $ARGS -s Subject -Smime-encoding=8b ./t.mbox > ./t.mbox 2>$E0
	cke0 8b-1 0 ./t.mbox '1438667850 113'
	echo ' From ' | $MAILX $ARGS -s Subject -Smime-encoding=8bit ./t.mbox >> ./t.mbox 2>$E0
	cke0 8b-2 0 ./t.mbox '1362130606 226'
	{ echo; echo 'From '; } | $MAILX $ARGS -s Subject -Smime-encoding=8b ./t.mbox >> ./t.mbox 2>$E0
	cke0 8b-3 0 ./t.mbox '1005743668 340'

	echo 'From ' | $MAILX $ARGS -s Subject -Smime-encoding=qp ./t.mbox > ./t.mbox 2>$E0
	cke0 qp-1 0 ./t.mbox '375766945 223'
	echo ' From ' | $MAILX $ARGS -s Subject -Smime-encoding=quoted-printable ./t.mbox >> ./t.mbox 2>$E0
	cke0 qp-2 0 ./t.mbox '2990002415 336'
	{ echo; echo 'From '; } | $MAILX $ARGS -s Subject -Smime-encoding=qp ./t.mbox >> ./t.mbox 2>$E0
	cke0 qp-3 0 ./t.mbox '106324493 560'

	echo 'From ' | $MAILX $ARGS -s Subject -Smime-encoding=b64 ./t.mbox > ./t.mbox 2>$E0
	cke0 b64-1 0 ./t.mbox '3415668873 212'
	echo ' From ' | $MAILX $ARGS -s Subject -Smime-encoding=base64 ./t.mbox >> ./t.mbox 2>$E0
	cke0 b64-2 0 ./t.mbox '3680643905 325'
	{ echo; echo 'From '; } | $MAILX $ARGS -s Subject -Smime-encoding=b64 ./t.mbox >> ./t.mbox 2>$E0
	cke0 b64-3 0 ./t.mbox '3097843053 541'

	t_epilog "$@"
} #}}}

t_xxxheads_rfc2047() { #{{{
	t_prolog "${@}"

	ts='a̲b̲c̲d̲e̲f̲h̲i̲k̲l̲m̲n̲o̲r̲s̲t̲u̲v̲w̲x̲z̲a̲b̲c̲d̲e̲f̲h̲i̲k̲l̲m̲n̲o̲r̲s̲t̲u̲v̲w̲x̲z̲'
	</dev/null ${MAILX} ${ARGS} ${ADDARG_UNI} -s "$ts" ./t0 2>${E0}
	cke0 0 0 ./t0 '644075718 327'
	echo | ${MAILX} ${ARGS} ${ADDARG_UNI} -s "$ts" ./t1 2>${E0}
	cke0 1 0 ./t1 '3392613492 373'

	# Single word (overlong line split -- bad standard! Requires injection of
	# artificial data!!  But can be prevented by using RFC 2047 encoding)
	i=$(${awk} 'BEGIN{for(i=0; i<92; ++i) printf "0123456789_"}')
	echo | ${MAILX} ${ARGS} -s "${i}" ./t2 2>${E0}
	cke0 2 0 ./t2 '3572991724 1716'

	# Combination of encoded words, space and tabs of varying sort
	echo | ${MAILX} ${ARGS} ${ADDARG_UNI} \
      -s "1Abrä Kaspas1 2Abra Katä	b_kaspas2  \
3Abrä Kaspas3   4Abrä Kaspas4    5Abrä Kaspas5     \
6Abra Kaspas6      7Abrä Kaspas7       8Abra Kaspas8        \
9Abra Kaspastäb4-3 	 	 	 10Abra Kaspas1 _ 11Abra Katäb1	\
12Abra Kadabrä1 After	Tab	after	Täb	this	is	NUTS" \
		./t3 2>${E0}
	cke0 3 0 ./t3 '2486173254 589'

	# Overlong multibyte sequence that must be forcefully split
	# todo This works even before v15.0, but only by accident
	echo | ${MAILX} ${ARGS} ${ADDARG_UNI} \
		-s "✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄\
✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄\
✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄✄" \
		./t4 2>${E0}
	cke0 4 0 ./t4 '502772465 657'

	# Trailing WS
	echo | ${MAILX} ${ARGS} \
		-s "1-1 	 B2 	 B3 	 B4 	 B5 	 B6 	 B\
1-2 	 B2 	 B3 	 B4 	 B5 	 B6 	 B\
1-3 	 B2 	 B3 	 B4 	 B5 	 B6 	 B\
1-4 	 B2 	 B3 	 B4 	 B5 	 B6 	 B\
1-5 	 B2 	 B3 	 B4 	 B5 	 B6 	 B\
1-6 	 B2 	 B3 	 B4 	 B5 	 B6 	 " \
		./t5 2>${E0}
	cke0 5 0 ./t5 '3135161683 293'

	# Leading and trailing WS
	echo | ${MAILX} ${ARGS} \
		-s "	 	 2-1 	 B2 	 B3 	 B4 	 B5 	 B6 	 B\
1-2 	 B2 	 B3 	 B4 	 B5 	 B6 	 B\
1-3 	 B2 	 B3 	 B4 	 B5 	 B6 	 B\
1-4 	 B2 	 B3 	 B4 	 B5 	 B6 	 " \
		./t6 2>${E0}
	cke0 6 0 ./t6 '3221845405 232'

	# RFC 2047 in an address field!	(Missing test caused v14.9.6!)
	echo "Dat Früchtchen riecht häußlich" |
		${MAILX} ${ARGS} ${ADDARG_UNI} -Sfullnames -Smta=test://./t7 \
			-s Hühöttchen \
			'Schnödes "Früchtchen" <do@du> (Hä!)' 2>${E0}
	cke0 7 0 ./t7 '3270368010 375'

	# RFC 2047 in an address field, and iconv involved
	if have_feat iconv; then
		${cat} > ./t8-in <<'_EOT'
From zaza@exam.ple  Fri Mar  2 21:31:56 2018
Date: Fri, 2 Mar 2018 20:31:45 +0000
From: z=?iso-8859-1?Q?=E1?=za <zaza@exam.ple>
To: dude <dude@exam.ple>
Subject: houston(...)
Message-ID: <abra@1>
MIME-Version: 1.0
Content-Type: text/plain; charset=iso-8859-1
Content-Disposition: inline
Content-Transfer-Encoding: 8bit

_EOT
		echo reply | ${MAILX} ${ARGS} ${ADDARG_UNI} \
			-Sfullnames -Sreply-in-same-charset \
			-Smta=test://t8 -Rf ./t8-in 2>${E0}
		cke0 8 0 ./t8 '2453939560 242'

		printf 'reply\ndätte\n' | ${MAILX} ${ARGS} ${ADDARG_UNI} \
			-Sfullnames -Sreply-in-same-charset \
			-Smta=test://t8-body -Rf ./t8-in 2>${E0}
		cke0 8body 0 ./t8-body '3681395067 341'

		# TODO This test is false: mx_mime_display_from_header() rewrite!!!
		${cat} > ./t9-in <<'_EOT'
From zaza@exam.ple  Mon Mar 21 20:49:17 2022
Date: Mon, 21 Mar 2022 20:49:17 +0100
From: za=?us-ascii?Q?=?=za <zaza@exam.ple>,
 za=??Q?=?=za <zaz2a@exam.ple>,
 za=???=?=za <zaz3a@exam.ple>,
 za=?us-ascii??=?=za <zaz4a@exam.ple>,
To: x <a@b.ple>
Subject: c
Message-ID: <a@1>
MIME-Version: 1.0
Content-Type: text/plain; charset=us-ascii
Content-Disposition: inline
Content-Transfer-Encoding: 8bit

_EOT
		echo type | ${MAILX} ${ARGS} \
			-Rf ./t9-in > ./t9 2>${EX}
		ck 9 0 ./t9 '1718457763 424' '762537659 75'
	else
		t_echoskip '[!8,9:!ICONV]'
	fi

	t_epilog "${@}"
} #}}}

t_iconv_mbyte_base64() { #{{{ TODO uses sed(1) and special *headline*!!
	t_prolog "${@}"

	if [ -n "${UTF8_LOCALE}" ] && have_feat multibyte-charsets && have_feat iconv; then
		# XXX assumes iconv(1) and iconv(3) share conversions
		if (</dev/null iconv -f ascii -t iso-2022-jp) >/dev/null 2>&1 ||
				(</dev/null iconv -f ascii -t euc-jp) >/dev/null 2>&1; then
			:
		else
			t_echoskip '[!ICONV/iconv(1):missing conversion(s)]'
			t_epilog "${@}"
			return
		fi
	else
		t_echoskip '[no UTF-8 locale or !MULTIBYTE-CHARSETS or !ICONV]'
		t_epilog "${@}"
		return
	fi

	if (</dev/null iconv -f ascii -t iso-2022-jp) >/dev/null 2>&1; then
		#{{{
		<<'_EOT' LC_ALL=${UTF8_LOCALE} ${MAILX} ${ARGS} \
				-Smta=test://t1_to_4 \
				-Sescape=! -Smime-encoding=base64 >${EX} 2>${E0}
set ttycharset=utf-8 sendcharsets=iso-2022-jp
m t1@exam.ple
!s Japanese from UTF-8 to ISO-2022-JP
シジュウカラ科（シジュウカラか、学名 Paridae）は、鳥類スズメ目の科である。シジュウカラ（四十雀）と総称されるが、狭義にはこの1種をシジュウカラと呼ぶ。

カンムリガラ（学名Parus cristatus）は、スズメ目シジュウカラ科に分類される鳥類の一種。


カンムリガラ（学名Parus cristatus）は、スズメ目シジュウカラ科に分類される鳥類の一種。

シジュウカラ科（シジュウカラか、学名 Paridae）は、鳥類スズメ目の科である。シジュウカラ（四十雀）と総称されるが、狭義にはこの1種をシジュウカラと呼ぶ。
!.
set ttycharset=iso-2022-jp charset-7bit=iso-2022-jp sendcharsets=utf-8
m t2@exam.ple
!s Japanese from ISO-2022-JP to UTF-8, eh, no, also ISO-2022-JP
$B%7%8%e%&%+%i2J!J%7%8%e%&%+%i$+!"3XL>(B Paridae$B!K$O!"D;N`%9%:%aL\$N2J$G$"$k!#%7%8%e%&%+%i!J;M==?}!K$HAm>N$5$l$k$,!"695A$K$O$3$N(B1$B<o$r%7%8%e%&%+%i$H8F$V!#(B

$B%+%s%`%j%,%i!J3XL>(BParus cristatus$B!K$O!"%9%:%aL\%7%8%e%&%+%i2J$KJ,N`$5$l$kD;N`$N0l<o!#(B


$B%+%s%`%j%,%i!J3XL>(BParus cristatus$B!K$O!"%9%:%aL\%7%8%e%&%+%i2J$KJ,N`$5$l$kD;N`$N0l<o!#(B

$B%7%8%e%&%+%i2J!J%7%8%e%&%+%i$+!"3XL>(B Paridae$B!K$O!"D;N`%9%:%aL\$N2J$G$"$k!#%7%8%e%&%+%i!J;M==?}!K$HAm>N$5$l$k$,!"695A$K$O$3$N(B1$B<o$r%7%8%e%&%+%i$H8F$V!#(B
!.
_EOT
		# }}} May not presume iconv output as long as roundtrip possible [489a7122]
		ck_ex0 1-estat
		${awk} 'BEGIN{h=1}/^$/{++h;next}{if(h % 2 == 1)print}' < ./t1_to_4 > ./t1
		cke0 1 - ./t1 '3855225379 726'
		ck0 2 - ${EX}

		printf 'eval f 1; eval write ./t3; eval type 1; eval type 2\n' |
			LC_ALL=${UTF8_LOCALE} ${MAILX} ${ARGS} \
				-S headline="%>%a%m %-18f %-16d %i%-s" \
				-Rf ./t1_to_4 >./t4 2>${E0}
		cke0 3 0 ./t3 '1259742080 686'
		# TODO check 4 - ./t4 '3214068822 2123'
			${sed} -e '/^\[-- M/d' < ./t4 > ./t4-x
			ck 4 - ./t4-x '1126114755 2027'
	else
		t_echoskip '[!1-4:ICONV/iconv(1):ISO-2022-JP unsupported]'
	fi

	if (</dev/null iconv -f ascii -t euc-jp) >/dev/null 2>&1; then
		#{{{
		<<'_EOT' LC_ALL=${UTF8_LOCALE} ${MAILX} ${ARGS} \
				-Smta=test://t5_to_8 \
				-Sescape=! -Smime-encoding=base64 >${EX} 2>${E0}
set ttycharset=utf-8 sendcharsets=euc-jp
m t1@exam.ple
!s Japanese from UTF-8 to EUC-JP
シジュウカラ科（シジュウカラか、学名 Paridae）は、鳥類スズメ目の科である。シジュウカラ（四十雀）と総称されるが、狭義にはこの1種をシジュウカラと呼ぶ。

カンムリガラ（学名Parus cristatus）は、スズメ目シジュウカラ科に分類される鳥類の一種。


カンムリガラ（学名Parus cristatus）は、スズメ目シジュウカラ科に分類される鳥類の一種。

シジュウカラ科（シジュウカラか、学名 Paridae）は、鳥類スズメ目の科である。シジュウカラ（四十雀）と総称されるが、狭義にはこの1種をシジュウカラと呼ぶ。
!.
set ttycharset=EUC-JP sendcharsets=utf-8
m t2@exam.ple
!s Japanese from EUC-JP to UTF-8
�����奦����ʡʥ����奦���餫����̾ Paridae�ˤϡ�Ļ�ॹ�����ܤβʤǤ��롣�����奦����ʻͽ����ˤ����Τ���뤬�������ˤϤ���1��򥷥��奦����ȸƤ֡�

�����ꥬ��ʳ�̾Parus cristatus�ˤϡ��������ܥ����奦����ʤ�ʬ�व���Ļ��ΰ�


�����ꥬ��ʳ�̾Parus cristatus�ˤϡ��������ܥ����奦����ʤ�ʬ�व���Ļ��ΰ�

�����奦����ʡʥ����奦���餫����̾ Paridae�ˤϡ�Ļ�ॹ�����ܤβʤǤ��롣�����奦����ʻͽ����ˤ����Τ���뤬�������ˤϤ���1��򥷥��奦����ȸƤ֡�
!.
_EOT
		#}}}
		ck_ex0 5-estat
		${awk} 'BEGIN{h=1}/^$/{++h;next}{if(h % 2 == 1)print}' < t5_to_8 > ./t5
		cke0 5 - ./t5 '1202207574 473'
		ck0 6 - ${EX}

		printf 'eval f 1; eval write ./t7; eval type 1; eval type 2\n' |
			LC_ALL=${UTF8_LOCALE} ${MAILX} ${ARGS} \
				-S headline="%>%a%m %-18f %-16d %i%-s" \
				-Rf ./t5_to_8 >./t8 2>${E0}
		cke0 7 0 ./t7 '1259742080 686'
		#TODO check 8 - ./t8 '2506063395 2075'
			${sed} -e '/^\[-- M/d' < ./t8 > ./t8-x
			ck 8 - ./t8-x '1326462994 1980'
	else
		t_echoskip '[!5-8:ICONV/iconv(1):EUC-JP unsupported]'
	fi

	t_epilog "${@}"
} #}}}

t_iconv_mainbody() { #{{{
	t_prolog "${@}"

	if [ -n "${UTF8_LOCALE}" ] && have_feat iconv; then :; else
		t_echoskip '[no UTF-8 locale or !ICONV]'
		t_epilog "${@}"
		return
	fi

	printf '–' | ${MAILX} ${ARGS} ${ADDARG_UNI} -Smta=test://t.mbox \
		-S charset-7bit=us-ascii -S charset-8bit=utf-8 \
		-s '–' over-the@rain.bow >${EX} 2>${E0}
	cke0 1 0 ./t.mbox '2571458951 252'
	ck0 2 - ${EX}

	printf '–' | ${MAILX} ${ARGS} ${ADDARG_UNI} -Smta=test://t.mbox \
		-S charset-7bit=us-ascii -S charset-8bit=us-ascii -Snomime-force-sendout \
		-s '–' over-the@rain.bow >${E0} 2>${EX}
	ck_exx 3
	ck 3 - ./t.mbox '2571458951 252'
	ck0 4 - ${E0} '3007987737 110'

	# The different iconv(3) implementations use different replacement sequence
	# types (character-wise, byte-wise, and the character(s) used differ)
	i="${MAILX_ICONV_MODE}"
	if [ -n "${i}" ]; then
		gpmX from 'my@self' sub '=?utf-8?B?8J+puQ==?=' body '🩹' > ./t5
		ck 5 0 ./t5 '3471036537 677'

		LC_ALL=C ${MAILX} ${ARGS} -Y 'p;xit' -Rf ./t5 >./t5-xxx 2>./${E0}
		ck_ex0 5-1-estat ${?}
		if [ ${i} -eq 13 ]; then
			cke0 5-2 - ./t5-xxx '1909828403 62' # * per byte
		elif [ ${i} -eq 12 ]; then
			cke0 5-3 - ./t5-xxx '1322133099 621' # ? per byte
		elif [ ${i} -eq 3 ]; then
			cke0 5-4 - ./t5-xxx '1016055915 615' # *
		else
			cke0 5-5 - ./t5-xxx '2418770324 615' # ?
		fi
	else
		t_echoskip '[!5:ICONV replacement unknown]'
	fi

	t_epilog "${@}"
} #}}}

t_mime_force_sendout() { #{{{
	t_prolog "${@}"

	if have_feat iconv; then :; else
		t_echoskip '[!ICONV]'
		t_epilog "${@}"
		return
	fi

	printf '\150\303\274' > ./.tmba
	printf 'ha' > ./.tsba
	printf '' > ./t.mbox

	printf '\150\303\244' | ${MAILX} ${ARGS} -Smta=test://t.mbox -s nogo -Snomime-force-sendout \
		over-the@rain.bow > ${EX} 2>&1
	ck0 1 4 ./t.mbox '3007987737 110'

	printf '\150\303\244' | ${MAILX} ${ARGS} -Smta=test://t.mbox -s go -Smime-force-sendout \
		over-the@rain.bow > ${E0} 2>&1
	cke0 2 0 ./t.mbox '1866273282 219'

	printf ha | ${MAILX} ${ARGS} -Smta=test://t.mbox -s nogo -Snomime-force-sendout \
		-a ./.tmba over-the@rain.bow > ${EX} 2>&1
	ck 3 4 ./t.mbox '1866273282 219' '483826185 119'

	printf ha | ${MAILX} ${ARGS} -Smta=test://t.mbox -s go -Smime-force-sendout \
		-a ./.tmba over-the@rain.bow > ${E0} 2>&1
	cke0 4 0 ./t.mbox '4275772439 882'

	printf ha | ${MAILX} ${ARGS} -Smta=test://t.mbox -s nogo -Snomime-force-sendout \
		-a ./.tsba -a ./.tmba over-the@rain.bow > ${EX} 2>&1
	ck 5 4 ./t.mbox '4275772439 882' '483826185 119'

	printf ha | ${MAILX} ${ARGS} -Smta=test://t.mbox -s go -Smime-force-sendout \
		-a ./.tsba -a ./.tmba over-the@rain.bow > ${E0} 2>&1
	cke0 6 0 ./t.mbox '3249858209 1735'

	printf '\150\303\244' | ${MAILX} ${ARGS} -Smta=test://t.mbox -s nogo -Snomime-force-sendout \
		-a ./.tsba -a ./.tmba over-the@rain.bow > ${EX} 2>&1
	ck 7 4 ./t.mbox '3249858209 1735' '3007987737 110'

	printf '\150\303\244' | ${MAILX} ${ARGS} -Smta=test://t.mbox -s go -Smime-force-sendout \
		-a ./.tsba -a ./.tmba over-the@rain.bow > ${E0} 2>&1
	cke0 8 0 ./t.mbox '1969206 2573'

	t_epilog "${@}"
} #}}}

t_ttycharset_detect() { #{{{
	t_prolog "$@"

	printf '☺' > u.txt
	cp u.txt '☺'.txt
	cp u.txt 'd�'.txt
	printf '☺, ☺, �tzi' > l.txt
	printf 'd�deld�' > l2.txt
	cp l2.txt 'd�'.txt
	cp l2.txt 'hö'.txt

	if have_feat iconv; then
		< u.txt $MAILX $ARGS -Sttycharset-detect=l1 -Ssendcharsets=utf8 \
			-a u.txt -s 'Kn�del' x@y > ./tic1 2> $E0
		cke0 ic-1 0 ./tic1 '339306247 693'

		< u.txt $MAILX $ARGS -Sttycharset-detect=l1 -Ssendcharsets=latin1,utf8 \
			-a u.txt -s 'Kn�del' x@y > ./tic2 2> $E0
		cke0 ic-2 0 ./tic2 '4118552667 695'

		< l.txt $MAILX $ARGS -Sttycharset-detect=l1 -Ssendcharsets=utf8,latin1 \
			-a l.txt -s '☺' x@y > ./tic3 2> $E0
		cke0 ic-3 0 ./tic3 '3511208580 766'

		< u.txt $MAILX $ARGS -Sttycharset-detect=l1 -Ssendcharsets=utf8,latin1 \
			-a l2.txt -a '☺'.txt -a 'd�'.txt -a 'd�'.txt -a 'hö'.txt \
			-s 'd�' x@y > ./tic4 2> $E0
		cke0 ic-4 0 ./tic4 '2619658389 1541'

		< u.txt $MAILX $ARGS -Sttycharset-detect=l1 -Siconv-disable \
			-a l2.txt -a '☺'.txt -a 'd�'.txt -a 'd�'.txt -a 'hö'.txt \
			-s 'd�' x@y > ./tic5 2> $E0
		cke0 ic-5 0 ./tic5 '75933530 1543'
	else
		t_echoskip '[!ic-1-5:!ICONV]'
	fi

	# with iconv: sendcharsets; without: (only) -detect
	< l.txt $MAILX $ARGS -Sttycharset-detect=l1 -Ssendcharsets=l1 -a l.txt -s '☺, �' x@y > ./tvar1 2> $E0
	cke0 var-1 0 ./tvar1 '328719751 765'

	# "same as ic-5"
	< u.txt $MAILX $ARGS -Sttycharset-detect=l1 -Ssendcharsets=l1 \
		-a l2.txt -a '☺'.txt -a 'd�'.txt -a 'd�'.txt -a 'hö'.txt \
		-s 'd�' x@y > ./tvar2 2> $E0
	cke0 var-2 0 ./tvar2 '75933530 1543'

	#..
	< l2.txt $MAILX $ARGS -Siconv-disable -Sttycharset-detect=CP1252 \
		-a l.txt -a u.txt -a l2.txt -a l2.txt=l1 -s "$($cat l2.txt)" x@y > ./tnic1 2> $E0
	cke0 nic-1 0 ./tnic1 '2175093842 1311'

	t_epilog "$@"
} #}}}

t_binary_mainbody() { #{{{
	t_prolog "${@}"

	printf 'abra\0\nka\r\ndabra' |
		${MAILX} ${ARGS} ${ADDARG_UNI} -s 'binary with carriage-return!' ./t.mbox >${EX} 2>${E0}
	cke0 1 0 ./t.mbox '1629827 239'
	ck0 2 - ${EX}

	printf 'p\necho\necho writing now\nwrite ./t5\n' |
		${MAILX} ${ARGS} -Rf -Spipe-application/octet-stream="?* ${cat} > ./t4" ./t.mbox >./t3 2>${E0}
	cke0 3 0 ./t3 '207118784 312'
	ck 4 - ./t4 '3817108933 15'
	ck 5 - ./t5 '3817108933 15'

	t_epilog "${@}"
} #}}}

t_C_opt_customhdr() { #{{{
	t_prolog "${@}"

	echo bla |
	${MAILX} ${ARGS} -Smta=test://t1 \
		-C 'C-One  :  Custom One Body' \
		-C 'C-Two:CustomTwoBody' \
		-C 'C-Three:	 	CustomThreeBody	' \
		-S customhdr='chdr1:  chdr1 body, chdr2:chdr2 body, chdr3: chdr3 body ' \
		this-goes@nowhere >./t1-x 2>${E0}
	ck_ex0 1-estat
	${cat} ./t1-x >> t1
	cke0 1 0 t1 '2535463301 238'

	printf 'm this-goes@nowhere\nbody\n!.
		unset customhdr
		m this-goes2@nowhere\nbody2\n!.
		set customhdr=%ccustom1 :  custom1  body%c
		m this-goes3@nowhere\nbody3\n!.
		set customhdr=%ccustom1 : custom1\\,  body ,	\\
				custom2: custom2  body ,  custom-3 : custom3 body ,\\
				custom-4:custom4-body	  %c
		m this-goes4@nowhere\nbody4\n!.
	' "'" "'" "'" "'" |
	${MAILX} ${ARGS} -Smta=test://t2 -Sescape=! \
		-C 'C-One  :  Custom One Body' \
		-C 'C-Two:CustomTwoBody' \
		-C 'C-Three:       	    CustomThreeBody	' \
		-C '	 C-Four:CustomFourBody	' \
		-C 'C-Five:CustomFiveBody' \
		-S customhdr='ch1:  b1 , ch2:b2, ch3:b3 ,ch4:b4,  ch5: b5 ' \
		> ./t2-x 2>${E0}
	ck_ex0 2-estat
	${cat} ./t2-x >> ./t2
	cke0 2 0 ./t2 '544085062 1086'

	</dev/null ${MAILX} ${ARGS} -Smta=test://t4 \
		-C 'C1 : 
 B
 1' \
		-C 'C2:B2' \
		x@y >./t3 2>${EX}
	ck 3 64 t3 '4294967295 0' '546006383 120'
	[ -f ./t4 ]; ck_exx 4

	</dev/null ${MAILX} ${ARGS} -Smta=test://t6 -S errexit \
		-C 'C1 : B 1' \
		-C 'C2:B2' \
		-S customhdr='c1:
		b1,
		c2: b2' \
		x@y >./t5 2>${EX}
	ck 5 64 t5 '4294967295 0' '1542667489 222'
	[ -f ./t6 ]; ck_exx 6

	</dev/null ${MAILX} ${ARGS} -Smta=test://t8 \
		-C 'C1 : B 1' \
		-C 'C2:B2' \
		-S customhdr='c1:
		b1,
		c2: b2' \
		x@y >./t7 2>${EX}
	ck 7 0 t7 '4294967295 0' '1263691576 247'
	ck 8 - t8 '3715667956 112'

	t_epilog "${@}"
}
#}}}
#}}}

# Operational basics with trivial tests {{{
t_alias() { #{{{
	t_prolog "${@}"

	#{{{
	<< '__EOT' ${MAILX} ${ARGS} -Smta=test://t1 > ./t2 2>${EX}
unalias a1
una a1
alias a1 ex1@a1.ple
a a1 ex2@a1.ple "EX3 <ex3@a1.ple>"
a a1 ex4@a1.ple
a a2 ex1@a2.ple ex2@a2.ple ex3@a2.ple ex4@a2.ple
a a3 a4
a a4 a5 ex1@a4.ple
a a5 a6
a a6 a7 ex1@a6.ple
a a7 a8
a a8 ex1@a8.ple
a a1
a a2
a a3
se fullnames
m a1
~c a2
~b a3
~r - '_EOT'
   This body is!
   This also body is!!
_EOT
~.
una a1 a2 a3
__EOT
	#}}}
	ck 1 0 ./t1 '139467786 277' '1620767763 80'
	ck 2 - ./t2 '1598893942 133'

	#{{{
	<< '__EOT' ${MAILX} ${ARGS} > ./t3 2>${E0}
commandalias x echo '"$?/$^ERRNAME"'
ec 1
alias a:bra!  ha@m beb@ra ha@m '' zeb@ra ha@m; x
a a:bra!; x
a ha@m	ham-expansion	ha@m '';x
a ha@m;x
a beb@ra  ceb@ra beb@ra1;x
a beb@ra;x
a ceb@ra  ceb@ra1;x
a ceb@ra;x
a deb@ris	 '';x
a deb@ris;x
ec 2
a - a:bra!;x
a - ha@m;x
a - beb@ra;x
a - ceb@ra;x
a - deb@ris;x
ec 3
una ha@m;x
a - a:bra!;x
una beb@ra;x
a - a:bra!;x
ec 4
una *;x;alias;x
ec 5
\a noexpa@and this@error1;x
a ha@m '\noexp@and' expa@and \\noexp@and2;x
alias ha@m;x
a - ha@m;x
a noexpa@and2 this@error2;x
a expa1@and this@error3;x
a expa@and \\expa1@and;x
a expa@and;x
a - ha@m;x
a - expa@and;x
ec 6
a ha@m reproducible_build alt@r
a - ha@m;x 0
alternates alt@r
a - ha@m;x 1
set posix # no effect 2023+
a - ha@m;x 2
set metoo
a - ha@m;x 3
unset posix
a - ha@m;x 4-
a -- ha@m;x 4--
a -+ ha@m;x 4-+
unalternates alt@r
unset metoo
a - ha@m;x 5-
a -- ha@m;x 5--
a -+ ha@m;x 5-+
__EOT
	#}}}
	cke0 3 0 ./t3 '4239815443 1436'

	# metoo {{{
	<< '__EOT' ${MAILX} ${ARGS} -Smta=test://t4 >${E0} 2>&1
a x a1 reproducible_build a2
a a1 a1-1@ex a1-2@ex
a a2 a3
a a3 al@ter reproducible_build a3@ex
m x
b1
~.
alt al@ter
m x
b2
~.
se metoo
m x
b3
~.
se posix # no effect 2023+
m x
b4
~.
uns metoo
m x
b5
~.
# (Historically X -> [X] (only X in []) would force inclusion)
a reproducible_build reproducible_build
a a2 a4
\a a4 '\'a4@ex # (one more)
a a4@ex a4-1@ex a4-2@ex
\m x
b6
~.
una a4
a a4 a4@ex
m x
b7
~.
__EOT
	#}}}
	cke0 4 0 ./t4 '3511439903 929'

	# TODO t_alias: mx_ALIAS_MAXEXP is compile-time constant,
	# TODO need to somehow provide its contents to the test, then test

	t_epilog "${@}"
} #}}}

t_charsetalias() { #{{{
	t_prolog "$@"

	#{{{
	<< '__EOT' $MAILX $ARGS > ./t1 2>$EX
commandalias x ec '"$?/$^ERRNAME"'
ec 1
charsetalias latin1 latin15;x
charsetali latin1;x
charset - latin1;x
ec 2
char cp1252 latin1  latin15 utf8	utf8 utf16;x
cha cp1252;x
cha latin15;x
cha utf8;x
ec 3
cha - cp1252;x
cha - latin15;x
cha - utf8;x
ec 4
cha latin1;x
cha - latin1;x
uncharsetalias latin15;x
cha latin1;x
cha - latin1;x
uncha latin1;x
cha - latin1;x
cha latin1;x
ec 5
cha x y;x
cha y '';x
cha '';x
cha - x;x
cha - '';x
uncha y '';x
uncha '';x
__EOT
	#}}}
	ck 1 0 ./t1 '14302361 529' '2519635983 440'

	t_epilog "$@"
} #}}}

t_shortcut() { #{{{
	t_prolog "${@}"

	#{{{
	<<- '__EOT' ${MAILX} ${ARGS} > ./t1 2>${E0}
	commandalias x echo '"$?/$^ERRNAME"'
	echo 1
	shortcut file1 expansion-of-file1;x
	shortcut file2 expansion-of-file2;x
	shortcut file3 expansion-of-file3;x
	shortcut   file4	 'expansion of file4'  'file 5' 'expansion of file5';x
	echo 2
	shortcut file1;x
	shortcut file2;x
	shortcut file3;x
	shortcut file4;x
	shortcut 'file 5';x
	echo 3
	shortcut;x
	__EOT
	#}}}
	cke0 1 0 ./t1 '1970515669 430'

	t_epilog "${@}"
} #}}}

t_netrc() { #{{{
	t_prolog "${@}"

	if have_feat netrc; then :; else
		t_echoskip '[!NETRC]'
		t_epilog "${@}"
		return
	fi

	#{{{
	${cat} << '__EOT' > ./.tnetrc
# comment
		machine x.local login a1 machine x.local login a2 password p2
		machine	x.local	login	a3	password	"p 3"
		machine
		pop.x.local
		login
		a2
		password
		p2-pop!
		machine *.x.local login a2 password p2-any!
		machine y.local login ausr password apass
		machine
		z.local password
		noupa
		# and unused default
		default login defacc password defpass
__EOT
	${chmod} 0600 ./.tnetrc
	#}}}

	printf 'netrc;echo =$?;netrc c;echo =$?;netr loa;echo =$?;netr s;echo =$?' |
		NETRC=./.tnetrc ${MAILX} ${ARGS} > ./t1 2>${E0}
	cke0 1 0 ./t1 '2911708535 542'

	#{{{
	<< '__EOT' NETRC=./.tnetrc ${MAILX} ${ARGS} > ./t2 2>${E0}
# Comment
ec ==host
netrc loo x.local
netrc loo y.local
netrc loo z.local
ec ==(re)load cache
netrc load;ec "$?/$^ERRNAME"
ec ==usr@host
netrc loo a1@x.local
netrc loo a2@x.local
netrc loo a3@x.local
netrc loo a4@x.local
ec ==clear cache
netrc clear;ec "$?/$^ERRNAME"
ec ==usr@x.host
netrc loo a2@pop.x.local
netrc loo a2@imap.x.local
netrc loo a2@smtp.x.local
ec ==usr@y.x.host
netrc loo a2@nono.smtp.x.local
ec ==[usr@]unknown-host
netrc loo a.local
netrc loo defacc@a.local
netrc loo a1@a.local
__EOT
	#}}}
	cke0 2 0 ./t2 '3076722625 893'

	t_epilog "${@}"
} #}}}

t_states_and_primary_secondary() { #{{{
	t_prolog "$@"

	{
		gpm from 'ex1@am.ple' sub s1 body b1
		gpmX from 'ex2@am.ple' sub s2 body 'b2, l1

			b2, l3'
		gpm from 'ex3@am.ple' sub s3 body b3
	} > ./t.tpl
	> nix

	#{{{
	$cat << '__EOT' > ./t.p
commandalias x ec '"$?/$^ERRNAME"'
\if ! [ -N hold && -N keep && -N keepsave ]; \xit 100; \en
! > ./t.rash
>cwd cwd # TODO v15-compat so that maildir:// can be tested <> MBOX relative path!
se MBOX=$p://$cwd/t-mbox.$p noinbox
if $f == %; se inbox="$p://t.$p"; en
Fi ./t.tpl;x
c * "$p://t.$p"; x
eval i "$o" "t.$p"; ec y; el; ec n; en
#
ec =N
Fi "$f";x;fi
h;x
fi "$f";x;fi
h;x
Fi nix
#
ec =U
fi "$f";x;fi
h;x
Fi "$f";x;fi
h;x
Fi nix
#
ec =-hold
uns hold
fi "$f";x;fi
h;x
Fi "$f";x;fi
h;x
Fi nix
#
ec =state
fi "$f";x
h;x
mb 1;x # (is default)
c 2 ./t.rash;x
Fi nix
Fi "$f";x;fi
h;x
Fi &;fi
h;x
Fi nix
#
ec =save
fi "$f";x;fi
s "./t-save.$p";x
h;x
ec empty!
Fi "$f";x;fi
h;x
Fi &;fi
h;x
Fi "./t-save.$p";fi
h;x
Fi nix
#
#
ec =refill,nokeepsave
Fi ./t.tpl;x
c * "$p://t.$p";x
uns keepsave
fi "$f";x;fi
h;x
s * &;x
h;x
Fi "$f";x;fi
h;x
Fi &;fi
h;x
Fi nix
#
#
ec =refill,hold
Fi ./t.tpl;x
c * "$p://t.$p";x
se hold
fi "$f";x;fi
s * &;x
h;x
Fi "$f";x;fi
h;x
Fi &;fi
h;x
Fi nix
#
#
ec =refill,nohold,nokeep
Fi ./t.tpl;x
c * "$p://t.$p";x
uns hold keep
fi "$f";x;fi
s * &;x
h;x
Fi &;fi
h;x
Fi nix
eval i "$o" "t.$p";ec n;el;ec y;en
__EOT
	#}}}

	< ./t.p $MAILX $ARGS -S p=mbox -S o=-f -S f=% > ./t1 2>$EX
	ck 1-1 0 ./t1 '2228916673 7126' '3778887936 129'
	[ -f ./t.mbox ]; ck_exx 1-2
	ck 1-3 - ./t-mbox.mbox '2668747897 3760'
	ck 1-4 - ./t-save.mbox '3292035903 131'

	$rm -f ./t.mbox ./t-mbox.mbox ./t-save.mbox
	< ./t.p $MAILX $ARGS -S p=mbox -S o=-f -S f=%:mbox://t.mbox > ./t2 2>$EX
	ck 2-1 0 ./t2 '2228916673 7126' '3778887936 129'
	[ -f ./t.mbox ]; ck_exx 2-2
	ck 2-3 - ./t-mbox.mbox '2668747897 3760'
	ck 2-4 - ./t-save.mbox '3292035903 131'

	#xxx check without %: prefix

	if have_feat maildir; then
		< ./t.p $MAILX $ARGS -S p=maildir -S o=-d -S f=% > ./t3 2>$EX
		ck 3-1 0 ./t3 '4156838174 7255' '3778887936 129'
		[ -d ./t.maildir ] &&
			[ -d ./t.maildir/tmp ] && [ -d ./t.maildir/new ] && [ -d ./t.maildir/cur ]; ck_exx 3-2
		#ck 3-3 - ./t.maildir
		#ck 3-4 - ./t-mbox.maildir
		ck 3-5 - ./t-save.maildir '1069891918 123'

		$rm -rf ./t.maildir ./t-mbox.maildir ./t-save.maildir
		< ./t.p $MAILX $ARGS -S p=maildir -S o=-d -S f=%:maildir://t.maildir > ./t4 2>$EX
		ck 4-1 0 ./t4 '4156838174 7255' '3778887936 129'
		[ -d ./t.maildir ] &&
			[ -d ./t.maildir/tmp ] && [ -d ./t.maildir/new ] && [ -d ./t.maildir/cur ]; ck_exx 4-2
		#ck 4-3 - ./t.maildir
		#ck 4-4 - ./t-mbox.maildir
		ck 4-5 - ./t-save.maildir '1069891918 123'

		#xxx check without %: prefix
	else
		t_echoskip '[!3,4:!MAILDIR]'
	fi

# TODO`seen' for "states" test above
	# touch,mbox,hold,preserve {{{
	<< '__EOT' $MAILX $ARGS > ./t5 2>$EX
\if ! [ -N hold && -N keep && -N keepsave ]; \xit 100; \en
commandalias x ec '"$?/$^ERRNAME"'
ec =1;se MBOX=./t5-2m;Fi ./t.tpl;x;c * ./t5-2;x;fi ./t5-2;x;ho1;mb1;tou1;x;tou2;ho2;mb2;x;mb3;tou3;ho3;x;pre3;x;Fi nix
ec =2;se MBOX=./t5-3m;Fi ./t.tpl;x;c * ./t5-3;x;fi %:./t5-3;x;mb1;ho1;tou1;x;ho2;tou2;mb2;x;tou3;mb3;ho3;x;Fi nix
ec =3;se MBOX=./t5-4m inbox=./t5-4;Fi ./t.tpl;x;c * "$inbox";x;fi%;x;mb1;ho1;tou1;x;tou2;ho2;mb2;x;tou3;mb3;ho3;x;Fi nix
se nohold noinbox nokeepsave nokeep
ec =4;se MBOX=./t5-5m;Fi ./t.tpl;x;c * ./t5-5;x;fi %:./t5-5;x;mb1;ho1;tou1;x;tou2;ho2;mb 2;x;mb3;tou3;ho 3;x;Fi nix
ec =5;se MBOX=./t5-6m inbox=./t5-6;Fi ./t.tpl;x;c * "$inbox";x;fi%;x;mb1;ho1;tou1;x;tou2;ho2;mb2;x;tou3;mb3;ho3;x;Fi nix
__EOT
	#}}}
	ck 5-1 0 ./t5 '474585476 594' '1023092311 479'
	ck 5-2 - ./t5-2 '2981580159 962'; [ -f ./t5-2m ]; ck_exx 5-2m
	ck 5-3 - ./t5-3 '1447808012 262'; ck 5-3m - ./t5-3m '286389240 700'
	ck 5-4 - ./t5-4 '1447808012 262'; ck 5-4m - ./t5-4m '286389240 700'
	ck 5-5 - ./t5-5 '3292035903 131'; ck 5-5m - ./t5-5m '3305129155 831'
	ck 5-6 - ./t5-6 '3292035903 131'; ck 5-6m - ./t5-6m '3305129155 831'

	t_epilog "$@"
} #}}}

t_specifying_sorting() { #{{{
	t_prolog "$@"

	{
		gpm fr a1 to 2 su s1 bo b1
		gpmx fr e1@a to x@y cc mid@3 su s2 bo b2 Status R
		gpmx fr e2@a to x@y,e1@a cc 'us@ex.amp us@ex.ample' su s3 bo b3 mid mid@1 hey1 yeh1
		gpmx fr e3@a to x@y,e2@a su 'Re: s3' bo b4 mid mid@2 irt mid@1 ref mid@1 Status O
		gpmx fr e4@a to x@y,e3@a su 'Re: s3' bo b5 mid mid@3 irt mid@2 ref 'mid@1 mid@2'
		gpmx fr e5@a to x@y,e4@a su 'Re: s3' bo b6 mid mid@4 irt mid@3 ref 'mid@1 mid@2 mid@3'
		gpmx fr e6@a to x@y su s7 bo b7 mid mid@5 hey2 yeh2
		gpmx fr e7@a to x@y su 'Re: s7' bo b8 mid mid@6 irt mid@5 ref mid@5 Status RO
		gpmx fr e8e@a to x@y su 'Re: s3' bo b9 mid mid@7 irt mid@1 ref mid@1
		gpm date 'Fri, 03 Dec 1999 11:36:47 +0000' fr a10 to 3 bcc us@ex.ample su s10 bo b10
	} > ./t.tpl
	ck tpl - ./t.tpl '2948526833 4886'

	#{{{
	<<- '__EOT' $MAILX $ARGS -Rf ./t.tpl > ./t1 2>$E0
ec def;h
ec date;sort date;h
ec from;sort from;h
ec size;sort size;h
ec status;sort status;h
ec subject;sort subject;h
ec thread;sort thread;h
ec to;sort to;h
#ec ==showname==;se showname
#ec def;h
#ec date;sort date;h
#ec from;sort from;h
#ec size;sort size;h
#ec status;sort status;h
#ec subject;sort subject;h
#ec thread;sort thread;h
#ec to;sort to;h
	__EOT
	#}}}
	cke0 1 0 ./t1 '2781961062 6444'

	#{{{
	$cp ./t.tpl ./t.tpl.mod
	<<- '__EOT' $MAILX $ARGS -f ./t.tpl.mod > ./t2 2>$EX
commandalias x echo '"$?/$^ERRNAME"'
ec 1,`,`
sea 1;x
sea `;x
sea `;x
ec *,`
sea *;x
sea `;x
ec .,`
sea .;x
sea `;x
ec 2,.,`,';'
sea 2;x
sea `;x
sea ';';x
ec +,.
sea +;x
sea .;x
ec -,.,';',`,.
sea -;x
sea .;x
sea ';';x
sea `;x
sea .;x
ec ^,.
sea ^;x
sea .;x
ec '$',.,';',.
sea '$';x
sea .;x
sea ';';x
sea .;x
ec 3-6,`,.
sea 3-6;x
# TODO Selectors that may also be used as endpoints include any of .;-+^$.
sea `;x
sea .;x
ec address,`
sea e1;x
sea `;x
sea E@;x
sea `;x
#XXX *showname*
ec ..allnet
set allnet
sea E@;x
sea E;x # !icase
sea e;x
sea e8;x
unset allnet
ec /
sea /1;x
sea /2;x
sea /;x
sea /re;x
ec ..searchheaders
sea /subject:re;x
set searchheaders
sea /subject:re;x
sea / ;x
sea /from:E8;x
unset searchheaders
ec @
sea @;x
sea @@@;x
sea @f@e@;x
sea @a@e@;x
sea @s@re;x
sea @hey@;x
sea @hey1@;x
sea @~t@to2@exam.ple;x
sea @c,b@us@ex.amp;x
sea @Date@'03 Dec';x
# TODO <,>,= (yet does full dump search)
ec :
sea :n;x
sea :o;x
sea :r;x
sea :u;x
ec ..flag
sea :f;x
flag 2 5;x
sea :f;x
unflag *;x
sea :f;x
ec ..answered
sea :a;x
answered 3 6;x
sea :a;x
unanswered *;x
sea :a;x
ec ..draft
sea :t;x
draft 2 5;x
sea :t;x
undraft *;x
sea :t;x
ec ..delete
sea :d;x
delete 4 7;x
sea :d;x
undelete 4 7;x
sea :d;x
# TODO :s, :S, :L, :l
	__EOT
	#}}}
	ck 2 0 ./t2 '3460117684 11416' '2513170272 1118'

	if have_feat regex; then
		#{{{
		<<- '__EOT' $MAILX $ARGS -Rf ./t.tpl > ./t3 2>$E0
commandalias x echo '"$?/$^ERRNAME"'
ec @
sea @hey.*@;x
sea @~t@'e[123]@a|to[13]@exam\.ple';x
sea @~(c|b)@^us@ex\.amp$;x
sea @~(c|b)@^us@ex\.ample$;x
sea @(c|b)@^us@ex\.ample$;x
sea @>@^b10?$;x
		__EOT
		#}}}
		cke0 3 0 ./t3 '1188076824 1084'
	else
		t_echoskip '[!3:!REGEX]'
	fi

	# TODO if have_feat imap-search; then
	#else
	#	t_echoskip '[!4:!IMAP-SEARCH]'
	# fi

	t_epilog "$@"
} #}}}
#}}}

# Operational basics with easy tests {{{
t_expandaddr() { #{{{
	# after: t_alias
	# MTA alias (and "forcename") specific part in t_mta_aliases()
	# This only tests from command line, rest later on (iff any)
	t_prolog "${@}"

	echo "${cat}" > ./t.cat
	${chmod} 0755 ./t.cat

	#
	</dev/null ${MAILX} ${ARGS} -Snoexpandaddr -Smta=test://t.mbox -ssub \
		-X'alias talias talias@exam.ple' \
		./t.file ' | ./t.cat > ./t.pipe' talias taddr@exam.ple \
		> ${E0} 2>${EX}
	ck 1 4 ./t.mbox '1216011460 138' '1873868530 156'
	ck0 2 - ${E0}

	#
	</dev/null ${MAILX} ${ARGS} -Snoexpandaddr -Smta=test://t.mbox -ssub \
		-Sexpandaddr \
		-X'alias talias talias@exam.ple' \
		./t.file ' | ./t.cat >./t.pipe' talias taddr@exam.ple \
		> ./t4 2>${E0}
	cke0 3 0 ./t.mbox '847567042 276'
	ck0 4 - ./t4
	ck 5 - t.file '1216011460 138'
	ck 6 - t.pipe '1216011460 138'

	#
	</dev/null ${MAILX} ${ARGS} -Snoexpandaddr -Smta=test://t.mbox -ssub \
		-Sexpandaddr=-all,+file,+pipe,+name,+addr \
		-X'alias talias talias@exam.ple' \
		./t.file ' | ./t.cat >./t.pipe' talias taddr@exam.ple \
		> ./t8 2>${E0}
	cke0 7 0 ./t.mbox '3682360102 414'
	ck0 8 - ./t8
	ck 9 - t.file '847567042 276'
	ck 10 - t.pipe '1216011460 138'

	#
	</dev/null ${MAILX} ${ARGS} -Snoexpandaddr -Smta=test://t.mbox -ssub \
		-Sexpandaddr=-all,+file,-file,+pipe,+name,+addr \
		-X'alias talias talias@exam.ple' \
		./t.file ' | ./t.cat >./t.pipe' talias taddr@exam.ple \
		> ${E0} 2>${EX}
	ck 11 4 ./t.mbox '1010907786 552' '782022112 67'
	ck0 12 - ${E0}
	ck 13 - t.file '847567042 276'
	ck 14 - t.pipe '1216011460 138'

	printf '' > ./t.pipe
	</dev/null ${MAILX} ${ARGS} -Snoexpandaddr -Smta=test://t.mbox -ssub \
		-Sexpandaddr=fail,-all,+file,-file,+pipe,+name,+addr \
		-X'alias talias talias@exam.ple' \
		./t.file ' | ./t.cat >./t.pipe' talias taddr@exam.ple \
		> ${E0} 2>${EX}
	ck 15 4 ./t.mbox '1010907786 552' '1386151458 176'
	ck0 16 - ${E0}
	ck 17 - t.file '847567042 276'
	ck0 18 - t.pipe

	#
	</dev/null ${MAILX} ${ARGS} -Snoexpandaddr -Smta=test://t.mbox -ssub \
		-Sexpandaddr=-all,+file,+pipe,-pipe,+name,+addr \
		-X'alias talias talias@exam.ple' \
		./t.file ' | ./t.cat >./t.pipe' talias taddr@exam.ple \
		> ${E0} 2>${EX}
	ck 19 4 ./t.mbox '3359494254 690' '1572385656 88'
	ck0 20 - ${E0}
	ck 21 - t.file '3682360102 414'
	ck0 22 - t.pipe

	</dev/null ${MAILX} ${ARGS} -Snoexpandaddr -Smta=test://t.mbox -ssub \
		-Sexpandaddr=fail,-all,+file,+pipe,-pipe,+name,+addr \
		-X'alias talias talias@exam.ple' \
		./t.file ' | ./t.cat >./t.pipe' talias taddr@exam.ple \
		> ${E0} 2>${EX}
	ck 23 4 ./t.mbox '3359494254 690' '4216713276 197'
	ck0 24 - ${E0}
	ck 25 - t.file '3682360102 414'
	ck0 26 - t.pipe

	#
	</dev/null ${MAILX} ${ARGS} -Snoexpandaddr -Smta=test://t.mbox -ssub \
		-Sexpandaddr=-all,+file,+pipe,+name,-name,+addr \
		-X'alias talias talias@exam.ple' \
		./t.file ' | ./t.cat >./t.pipe' talias taddr@exam.ple \
		> ${EX} 2>${E0}
	cke0 27 0 ./t.mbox '3735108703 828'
	ck0 28 - ${EX}
	ck 29 - t.file '1010907786 552'
	ck 30 - t.pipe '1216011460 138'

	</dev/null ${MAILX} ${ARGS} -Snoexpandaddr -Smta=test://t.mbox -ssub \
		-Sexpandaddr=-all,+file,+pipe,+name,-name,+addr \
		./t.file ' | ./t.cat >./t.pipe' talias taddr@exam.ple \
		> ${E0} 2>${EX}
	ck 31 4 ./t.mbox '4225234603 949' '379141463 88'
	ck0 32 - ${E0}
	ck 33 - t.file '452731060 673'
	ck 34 - t.pipe '1905076731 121'

	printf '' > ./t.pipe
	</dev/null ${MAILX} ${ARGS} -Snoexpandaddr -Smta=test://t.mbox -ssub \
		-Sexpandaddr=fail,-all,+file,+pipe,+name,-name,+addr \
		./t.file ' | ./t.cat >./t.pipe' talias taddr@exam.ple \
		> ${E0} 2>${EX}
	ck 35 4 ./t.mbox '4225234603 949' '974325359 197'
	ck0 36 - ${E0}
	ck 37 - t.file '452731060 673'
	ck0 38 - t.pipe

	#
	</dev/null ${MAILX} ${ARGS} -Snoexpandaddr -Smta=test://t.mbox -ssub \
		-Sexpandaddr=-all,+file,+pipe,+name,+addr,-addr \
		-X'alias talias talias@exam.ple' \
		./t.file ' | ./t.cat >./t.pipe' talias taddr@exam.ple \
		> ${E0} 2>${EX}
	ck 39 4 ./t.mbox '4225234603 949' '2504805608 163'
	ck0 40 - ${E0}
	ck 41 - t.file '1975297706 775'
	ck 42 - t.pipe '130065764 102'

	</dev/null ${MAILX} ${ARGS} -Snoexpandaddr -Smta=test://t.mbox -ssub \
		-Sexpandaddr=-all,+file,+pipe,+name,+addr,-addr \
		-X'alias talias talias@exam.ple' \
		./t.file ' | ./t.cat >./t.pipe' talias taddr@exam.ple \
		> ${E0} 2>${EX}
	ck 43 4 ./t.mbox '4225234603 949' '2504805608 163'
	ck0 44 - ${E0}
	ck 45 - t.file '1004872610 877'
	ck 46 - t.pipe '130065764 102'

	printf '' > ./t.pipe
	</dev/null ${MAILX} ${ARGS} -Snoexpandaddr -Smta=test://t.mbox -ssub \
		-Sexpandaddr=fail,-all,+file,+pipe,+name,+addr,-addr \
		-X'alias talias talias@exam.ple' \
		./t.file ' | ./t.cat >./t.pipe' talias taddr@exam.ple \
		> ${E0} 2>${EX}
	ck 47 4 ./t.mbox '4225234603 949' '1683527595 272'
	ck0 48 - ${E0}
	ck 49 - t.file '1004872610 877'
	ck0 50 - t.pipe

	#
	</dev/null ${MAILX} ${ARGS} -Snoexpandaddr -Smta=test://t.mbox -ssub \
		-Sexpandaddr=-all,+addr \
		taddr@exam.ple this@@c.example \
		> ${E0} 2>${EX}
	ck 51 4 ./t.mbox '473729143 1070' '1486413575 72'
	ck0 52 - ${E0}

	</dev/null ${MAILX} ${ARGS} -Snoexpandaddr -Smta=test://t.mbox -ssub \
		-Sexpandaddr=-all,failinvaddr \
		taddr@exam.ple this@@c.example \
		> ${E0} 2>${EX}
	ck 53 4 ./t.mbox '473729143 1070' '1717880882 181'
	ck0 54 - ${E0}

	#
	</dev/null ${MAILX} ${ARGS} -Snoexpandaddr -Smta=test://t.mbox -ssub \
		-Sthis=taddr@exam.ple -Sexpandaddr \
		-c '\$this' -b '\$this' '\$this' \
		> ${E0} 2>${EX}
	ck 55 4 ./t.mbox '473729143 1070' '2798478776 150'
	ck0 56 - ${E0}

	</dev/null ${MAILX} ${ARGS} -Snoexpandaddr -Smta=test://t.mbox -ssub \
		-Sthis=taddr@exam.ple -Sexpandaddr=shquote \
		-c '\$this' -b '\$this' '\$this' \
		> ${EX} 2>${E0}
	cke0 57 0 ./t.mbox '398243793 1191'
	ck0 58 - ${EX}

	#
	printf '' > ./t.mbox
	<<-_EOT ${MAILX} ${ARGS} -Snoexpandaddr -Smta=test://t.mbox -t -ssub \
		-Sexpandaddr=-all,+fcc \
		> ${EX} 2>${E0}
	Fcc: t.file1
	Fcc: t.file2
	_EOT
	ck0e0 59 0 ./t.mbox
	ck0 60 - ${EX}
	ck 61 - t.file1 '130065764 102'
	ck 62 - t.file2 '130065764 102'

	printf '' > ./t.mbox
	<<-_EOT ${MAILX} ${ARGS} -Snoexpandaddr -Smta=test://t.mbox -t -ssub \
		-Sexpandaddr=-all,+file \
		> ${EX} 2>${E0}
	Fcc: t.file1
	Fcc: t.file2
	_EOT
	ck0e0 63 0 ./t.mbox
	ck0 64 - ${EX}
	ck 65 - t.file1 '2463545576 204'
	ck 66 - t.file2 '2463545576 204'

	printf '' > ./t.mbox
	<<-_EOT ${MAILX} ${ARGS} -Snoexpandaddr -Smta=test://t.mbox -t -ssub \
		-Sexpandaddr=-all,+file,-fcc \
		> ${EX} 2>${E0}
	Fcc: t.file1
	Fcc: t.file2
	_EOT
	ck0e0 67 0 ./t.mbox
	ck0 68 - ${EX}
	ck 69 - t.file1 '878848030 306'
	ck 70 - t.file2 '878848030 306'

	printf '' > ./t.mbox
	<<-_EOT ${MAILX} ${ARGS} -Snoexpandaddr -Smta=test://t.mbox -t -ssub \
		-Sexpandaddr=-all,+fcc,-file \
		> ${E0} 2>${EX}
	Fcc: t.file1
	Fcc: t.file2
	_EOT
	ck0 71 4 ./t.mbox '966005619 217'
	ck0 72 - ${E0}
	ck 73 - t.file1 '878848030 306'
	ck 74 - t.file2 '878848030 306'

	printf '' > ./t.mbox
	<<-_EOT ${MAILX} ${ARGS} -Snoexpandaddr -Smta=test://t.mbox -t -ssub \
		-Sexpandaddr=-all,fail,+addr \
		> ${E0} 2>${EX}
	Fcc: t.file1
	Fcc: t.file2
	To: never@exam.ple
	_EOT
	ck0 75 4 ./t.mbox '1348243337 241'
	ck0 76 - ${E0}
	ck 77 - t.file1 '878848030 306'
	ck 78 - t.file2 '878848030 306'

	#
	printf '' > ./t.mbox
	<<-_EOT ${MAILX} ${ARGS} -Snoexpandaddr -Smta=test://t.mbox -t -ssub \
		-Sexpandaddr=fail,domaincheck \
		> ${EX} 2>${E0}
	To: one@localhost
	_EOT
	cke0 79 0 ./t.mbox '171635532 120'
	ck0 80 - ${EX}

	<<-_EOT ${MAILX} ${ARGS} -Snoexpandaddr -Smta=test://t.mbox -t -ssub \
		-Sexpandaddr=domaincheck \
		> ${E0} 2>${EX}
	To: one@localhost  ,	 	Hey two <two@exam.ple>, Trouble <three@tro.uble>
	_EOT
	ck 81 4 ./t.mbox '2659464839 240' '1783661302 158'
	ck0 82 - ${E0}

	<<-_EOT ${MAILX} ${ARGS} -Snoexpandaddr -Smta=test://t.mbox -t -ssub \
		-Sexpandaddr=fail,domaincheck \
		> ${E0} 2>${EX}
	To: one@localhost  ,		Hey two <two@exam.ple>, Trouble <three@tro.uble>
	_EOT
	ck 83 4 ./t.mbox '2659464839 240' '1981116683 267'
	ck0 84 - ${E0}

	<<-_EOT ${MAILX} ${ARGS} -Snoexpandaddr -Smta=test://t.mbox -t -ssub \
		-Sexpandaddr=fail,domaincheck -Sexpandaddr-domaincheck=exam.ple,tro.uble \
		-Sfullnames > ${EX} 2>${E0}
	To: one@localhost  ,		Hey two <two@exam.ple>, Trouble <three@tro.uble>
	_EOT
	cke0 85 0 ./t.mbox '1670655701 410'
	ck0 86 - ${EX}

	#
	printf 'To: <reproducible_build>' |
		${MAILX} ${ARGS} -Snoexpandaddr -Smta=test://t87.mbox -t -ssub \
			-Sexpandaddr=nametoaddr \
			-Sfullnames > ${EX} 2>${E0}
	cke0 87 0 ./t87.mbox '1288059511 146'
	ck0 88 - ${EX}

	printf 'To: <reproducible_build>' |
		${MAILX} ${ARGS} -Snoexpandaddr -Smta=test://t89.mbox -t -ssub \
			-Sexpandaddr=nametoaddr -Shostname=nowhere \
			> ${EX} 2>${E0}
	cke0 89 0 ./t89.mbox '961894717 201'
	ck0 90 - ${EX}

	t_epilog "${@}"
} #}}}

t_mta_aliases() { #{{{
	# after: t_expandaddr
	t_prolog "${@}"

	if have_feat mta-aliases; then :; else
		t_echoskip '[!MTA_ALIASES]'
		t_epilog "${@}"
		return
	fi

	#{{{
	${cat} > ./t.ali << '__EOT'

	# Comment


a1: ex1@a1.ple  , 
  ex2@a1.ple, ex 3 <ex3@a1.ple> ,
  ex4@a1.ple	 
a2:	  ex1@a2.ple  , 	ex2@a2.ple,a2_2
a2_2:ex3@a2.ple,ex4@a2.ple
a3: a4
a4: a5,
# Comment
	 	# More comment
 	ex1@a4.ple
# Comment
a5: a6
a6: a7  , ex1@a6.ple
a7: a8,a9
a8: ex1@a8.ple
__EOT
	#}}}

	</dev/null ${MAILX} ${ARGS} -Smta=test://t.mbox -Smta-aliases=./t.ali -X mtaaliases -X xit > ./tlist 2>${E0}
	cke0 list 0 ./tlist '3895685295 198'

	</dev/null ${MAILX} ${ARGS} -Smta=test://t.mbox \
		-Smta-aliases=./t.ali \
		-Y 'def y {
			x a1;x a2;x a2_2;x a3;x a4;x a5;x a6;x a7;x a8;x a9;x a10
		}
		\commandali x \\mtaali -
		\call y
		\commandali x \\mtaali
		\call y
		' > ./tlook 2>${EX}
	ck look 0 ./tlook '206734032 511' '2628536915 170'

	echo | ${MAILX} ${ARGS} -Smta=test://t.mbox -Smta-aliases=./t.ali -b a3 -c a2 a1 > ${E0} 2>&1
	cke0 1 0 ./t.mbox '3950607105 236'

	## xxx The following are actually *expandaddr* tests!!

	# May not send plain names over SMTP!
	if have_feat smtp; then
		</dev/null ${MAILX} ${ARGS} -Snoexpandaddr \
			-Smta=smtp://laber.backe -Ssmtp-config=-ehlo \
			-Smta-aliases=./t.ali \
			-b a3 -c a2 a1 > ${E0} 2>${EX}
		ck_exx 3
		ck 4 - ./t.mbox '3950607105 236' # (unchanged)
		ck0 5 - ${E0} '4148718303 252'

		# TODO no *smtp-debug*, yet uses "-Sescape=! -Y '!: set debug'"
		</dev/null $MAILX $ARGS -Snoexpandaddr -Sexpandaddr=fail,-all,+addr,+forcename \
			-Smta=smtp://laber.backe -Ssmtp-config=-ehlo \
			-Smta-aliases=./t.ali \
			-Sescape=! -Y '!: set debug' \
			-b a3 -c a2 a1 > $E0 2>$EX
		ck0 5ok.1 0 $E0
		ck 5ok.2 - $EX '2896355916 1256'
	else
		t_echoskip '[!3-5ok:!SMTP]'
	fi

	# xxx for false-positive SMTP test we would need some mocking
	echo | ${MAILX} ${ARGS} -Smta=test://t.mbox -Sexpandaddr=fail,-name -Smta-aliases=./t.ali \
		-b a3 -c a2 a1 > ${E0} 2>${EX}
	ck_exx 6
	ck 7 - ./t.mbox '3950607105 236'
	ck0 8 - ${E0} '1698487609 193'

	echo | ${MAILX} ${ARGS} -Smta=test://t.mbox -Sexpandaddr=-name -Smta-aliases=./t.ali \
		-Sfullnames -b a3 -c a2 a1 > ${E0} 2>${EX}
	ck 9 4 ./t.mbox '1478069304 475'
	ck0 10 - ${E0} '1809306196 84'

	echo 'a9:nine@nine.nine' >> ./t.ali

	echo | ${MAILX} ${ARGS} -Smta=test://t.mbox -Sexpandaddr=fail,-name -Smta-aliases=./t.ali \
		-b a3 -c a2 a1 > ${E0} 2>&1
	cke0 11 0 ./t.mbox '176233680 723'

	#{{{
	<< '__EOT' ${MAILX} ${ARGS} -Scat="${cat}" -Smta=test://t.mbox -Sescape=! -Smta-aliases=./t.ali > ./t14 2>${EX}
se expandaddr=-name fullnames
mail a1
!c a2
!:ec "$?/$^ERRNAME"
!^header insert bcc a3
!:ec "$?/$^ERRNAME"
!:se expandaddr
!t a1
!c a2
!:ec "$?/$^ERRNAME"
!^h i bcc a3
!:ec "$?/$^ERRNAME"
!.
ec and, once again, check that cache is updated
# Enclose one pipe in quotes: immense stress for our stupid address parser:(
eval !echo \"a10:./t.f1,|"$cat">./t.p1,\\\"|"$cat" > ./t.p2\\\",./t.f2\" >> ./t.ali
mtaaliases load
mail a1
!c a2
!:ec "$?/$^ERRNAME"
!^h i bcc a3
!:echo "$?/$^ERRNAME"
!.
ec trigger happiness
uns fullnames
mail a1
!c a2
!:ec "$?/$^ERRNAME"
!^h i bcc "a3 a10"
!:ec "$?/$^ERRNAME"
!.
__EOT
	#}}}
	ck 13 0 ./t.mbox '53891473 1478' '4242347829 345'
	ck 14 - ./t14 '2924332769 158'
	ck 15 - ./t.f1 '2635873594 247'
	ck 16 - ./t.p1 '2635873594 247'
	ck 17 - ./t.p2 '2635873594 247'
	ck 18 - ./t.f2 '2635873594 247'

	# TODO t_mta_aliases: mx_ALIAS_MAXEXP is compile-time constant,
	# TODO need to somehow provide its contents to the test, then test

	t_epilog "${@}"
} #}}}

t_filetype() { #{{{
	t_prolog "$@"

	printf 'm m1@e.t\nL1\nHy1\n~.\nm m2@e.t\nL2\nHy2\n~@ %s\n~.\n' \
		"${TOPDIR}snailmail.jpg" | $MAILX $ARGS -Smta=test://t.mbox > $E0 2>&1
	cke0 1 0 ./t.mbox '970408791 13538'

	if (echo | gzip -c) >/dev/null 2>&1; then
		{
			printf 'File "%s"\ncopy 1 ./t2.mbox.gz\ncopy 2 ./t2.mbox.gz' \
				./t.mbox | $MAILX $ARGS -X'filetype gz gzip\ -dc gzip\ -c'
			printf 'File ./t2.mbox.gz\ncopy * ./t2.mbox\n' |
				$MAILX $ARGS -X'filetype gz gzip\ -dc gzip\ -c'
		} > ./t3 2>$E0
		cke0 2 - ./t2.mbox '970408791 13538'
		ck 3 - ./t3 '4165397337 97'
	else
		t_echoskip '[!2-3:missing gzip(1)]'
	fi

	{
		printf 'File "%s"\ncopy 1 ./t4.mbox.gz
				copy 2 ./t4.mbox.gz
				copy 1 ./t4.mbox.gz
				copy 2 ./t4.mbox.gz
				' ./t.mbox |
			$MAILX $ARGS \
				-X'filetype gz gzip\ -dc gzip\ -c' \
				-X'filetype mbox.gz "$sed 1,3d|$cat" \
				"echo eins;echo zwei;echo und mit $sed bist Du dabei;$cat"'
		printf 'File ./t4.mbox.gz\ncopy * ./t4.mbox\n' |
			$MAILX $ARGS \
				-X'filetype gz gzip\ -dc gzip\ -c' \
				-X'filetype mbox.gz "$sed 1,3d|$cat" kill\ 0'
	} > ./t5 2>$E0
	cke0 4 - ./t4.mbox '2964866653 27096'
	ck 5 - ./t5 '2735232731 163'

	t_epilog "$@"
} #}}}

t_e_H_L_opts() { #{{{
	t_prolog "${@}"

	touch ./t.mbox
	${MAILX} ${ARGS} -ef ./t.mbox >${EX} 2>&1
	echo ${?} > ./t1

	printf 'm me@exam.ple\nLine 1.\nHello.\n~.\n' |
	${MAILX} ${ARGS} -Smta=test://t.mbox >>${EX} 2>&1
	printf 'm you@exam.ple\nLine 1.\nBye.\n~.\n' |
	${MAILX} ${ARGS} -Smta=test://t.mbox >>${EX} 2>&1

	${MAILX} ${ARGS} -ef ./t.mbox >>${EX} 2>&1
	echo ${?} >> ./t1
	${MAILX} ${ARGS} -efL @t@me ./t.mbox >>${EX} 2>&1
	echo ${?} >> ./t1
	${MAILX} ${ARGS} -efL @t@you ./t.mbox >>${EX} 2>&1
	echo ${?} >> ./t1
	${MAILX} ${ARGS} -efL '@>@Line 1' ./t.mbox >>${EX} 2>&1
	echo ${?} >> ./t1
	${MAILX} ${ARGS} -efL '@>@Hello.' ./t.mbox >>${EX} 2>&1
	echo ${?} >> ./t1
	${MAILX} ${ARGS} -efL '@>@Bye.' ./t.mbox >>${EX} 2>&1
	echo ${?} >> ./t1
	${MAILX} ${ARGS} -efL '@>@Good bye.' ./t.mbox >>${EX} 2>&1
	echo ${?} >> ./t1

	${MAILX} ${ARGS} -fH ./t.mbox >> ./t1 2>>${EX}
	echo ${?} >> ./t1
	${MAILX} ${ARGS} -fL @t@me ./t.mbox >> ./t1 2>>${EX}
	echo ${?} >> ./t1
	${MAILX} ${ARGS} -fL @t@you ./t.mbox >> ./t1 2>>${EX}
	echo ${?} >> ./t1
	${MAILX} ${ARGS} -fL '@>@Line 1' ./t.mbox >> ./t1 2>>${EX}
	echo ${?} >> ./t1
	${MAILX} ${ARGS} -fL '@>@Hello.' ./t.mbox >> ./t1 2>>${EX}
	echo ${?} >> ./t1
	${MAILX} ${ARGS} -fL '@>@Bye.' ./t.mbox >> ./t1 2>>${EX}
	echo ${?} >> ./t1
	echo 'reproducible_build: pre' >> ${EX}
	${MAILX} ${ARGS} -fL '@>@Good bye.' ./t.mbox >>./t1 2>>${EX}
	echo ${?} >> ./t1

	ck 1 - ./t1 '1369201287 670' '3083667687 67'

	##

	printf 'm me1@exam.ple\n~s subject cab\nLine 1.\n~.\n' |
	${MAILX} ${ARGS} -Smta=test://t.mbox \
		-r '' -X 'set from=pony1@$LOGNAME' >${E0} 2>&1
	printf 'm me2@exam.ple\n~s subject bac\nLine 12.\n~.\n' |
	${MAILX} ${ARGS} -Smta=test://t.mbox \
		-r '' -X 'set from=pony2@$LOGNAME' >>${E0} 2>&1
	printf 'm me3@exam.ple\n~s subject abc\nLine 123.\n~.\n' |
	${MAILX} ${ARGS} -Smta=test://t.mbox \
		-r '' -X 'set from=pony3@$LOGNAME' >>${E0} 2>&1
	${MAILX} ${ARGS} -S on-mailbox-event=ome -X 'define ome {
			if $1 == open
				echo ome size; set autosort=size showname showto
			end
		}' -fH ./t.mbox > ./t2 2>>${E0}
	cke0 2 0 ./t2 '3285796114 409'

	${MAILX} ${ARGS} -S on-mailbox-event=ome -X 'define ome {
			if $1 == open
				echo ome subject; set autosort=subject showname showto
			end
		}' -fH ./t.mbox > ./t3 2>${E0}
	cke0 3 0 ./t3 '922425541 412'

	${MAILX} ${ARGS} -S on-mailbox-event=ome -X 'define ome {
			if $1 == open
				echo ome from; set autosort=from showto
			end
		}' -fH ./t.mbox > ./t4 2>${E0}
	cke0 4 0 ./t4 '3327093881 409'

	${MAILX} ${ARGS} -S on-mailbox-event=ome -X 'define ome {
			if $1 == open
				echo ome to; set autosort=to showto
			end
		}' -fH ./t.mbox > ./t5 2>${E0}
	cke0 5 0 ./t5 '3769863165 407'

	ck 6 - ./t.mbox '3540578520 839'

	t_epilog "${@}"
} #}}}

t_on_mailbox() { #{{{
	t_prolog "$@"

	gm from 'ex1@am.ple' sub s1 > ./t1x.mbox
	gm from 'ex2@am.ple' sub s2 > ./t1y.mbox
	gm from 'ex3@am.ple' sub s3 > ./t1z.mbox

	xfolder=$($pwd)

	#{{{
	</dev/null $MAILX $ARGS -Y '#
\se noautosort noshowto \
	on-mailbox-event=ome on-mailbox-event-+t1x.mbox=ome-z on-mailbox-event-+t1y.mbox=ome-z
\def ome {
	\echon "ome #<$#> 1<$1> <$mailbox-basename,$mailbox-display,$mailbox-read-only>: "
	\if $1 == open
		\ec "open as<$autosort> showto<$showto> kuh<$kuh>"
		\se autosort=to showto kuh=muh
	\eli $1 == newmail
		\ec "newmail as<$autosort> showto<$showto> kuh<$kuh>"
		\se autosort=from kuh=wuff
		\ec =newest;\sea:N;\ec =all;\sea*
	\el
		\ec
	\end
}
\def ome-z {
	\ec ome-z; \xcall ome "$@"
}
\def em {
	\ec "$@ as<$autosort> showto<$showto> kuh<$kuh>"
}
\commandalias e \call em
#
e 1;\Fi ./t1x.mbox
e 2;\h;\newmail
e 3;\!'"$cat"' ./t1y.mbox >> ./t1x.mbox
e 4;\newmail
e 5;\h
e 6;\!'"$cat"' ./t1y.mbox >> ./t1x.mbox
e 7;\se header;\newmail;\uns header
e 8;\h
#
\se folder='"$xfolder"'
#
e 11;\Fi +t1y.mbox
e 12;\h;\newmail
e 13;\!'"$cat"' ./t1z.mbox >> ./t1y.mbox
e 14;\newmail
e 15;\h
#
e 21;\Fi ./t1x.mbox
e 22;\h;\newmail
e 23;\!'"$cat"' ./t1z.mbox >> ./t1x.mbox
e 24;\newmail
e 25;\h
' \
		-R > ./t1 2>$E0
	#}}}
	cke0 1 0 ./t1 '292522297 4042'

	t_epilog "$@"
} #}}}

t_q_t_etc_opts() { #{{{
	# Simple, if we need more here, place in a later vim fold!
	t_prolog "${@}"

	# Three tests for MIME encoding and (a bit) content classification.
	# At the same time testing -q FILE, < FILE and -t FILE
	t__put_body > ./t.in

	< ./t.in ${MAILX} ${ARGS} ${ADDARG_UNI} -a ./t.in -s "$(t__put_subject)" ./t1 > ${E0} 2>&1
	cke0 1 0 ./t1 '62109864 6646'

	< /dev/null ${MAILX} ${ARGS} ${ADDARG_UNI} -a ./t.in -s "$(t__put_subject)" -q ./t.in ./t2 > ${E0} 2>&1
	cke0 2 0 ./t2 '62109864 6646'

	( echo "To: ./t3" && echo "Subject: $(t__put_subject)" && echo &&
		${cat} ./t.in
	) | ${MAILX} ${ARGS} ${ADDARG_UNI} -Snodot -a ./t.in -t > ${E0} 2>&1
	cke0 3 0 ./t3 '62109864 6646'

	# Check comments in the header
	<<'_EOT' ${MAILX} ${ARGS} -Snodot -t ./t4 > ${E0} 2>&1
# Ein Kommentar
From: du@da
# Noch ein Kommentar
Subject	  :		 hey you
# Nachgestelltes Kommentar

BOOOM
_EOT
	cke0 4 0 ./t4 '1256637859 138'

	# ?MODifier suffix
	printf '' > ./t10
	(	echo 'To?single	 : ./t.to1 t.to1-2  ' &&
		echo 'CC: ./t.cc1 ./t.cc2' &&
		echo 'BcC?sin	: ./t.bcc1 .t.bcc1-2 ' &&
		echo 'To?	 : ./t.to2 .t.to2-2 ' &&
		echo &&
		echo body
	) | ${MAILX} ${ARGS} ${ADDARG_UNI} -Snodot -t -Smta=test://t10 > ${E0} 2>&1
	cke0 5 0 './t.to1 t.to1-2' '2948857341 94'
	ck 6 - ./t.cc1 '2948857341 94'
	ck 7 - ./t.cc2 '2948857341 94'
	ck 8 - './t.bcc1 .t.bcc1-2' '2948857341 94'
	ck 9 - './t.to2 .t.to2-2' '2948857341 94'
	ck0 10 - ./t10

	# Check *dot*
	printf 'From: a@b\n\na\n.\n~.\nec b\n' > ./t.in

	<./t.in ${MAILX} ${ARGS} -Snodot -t ./t11 > ${E0} 2>&1
	cke0 11 0 ./t11 '2878952184 115'

	<./t.in ${MAILX} ${ARGS} -Snodot -~ -t ./t12 > ${E0} 2>&1
	cke0 12 0 ./t12 '2878952184 115'

	<./t.in ${MAILX} ${ARGS} -Sdot -t ./t13 > ${E0} 2>&1
	cke0 13 0 ./t13 '2718917386 113'

	<./t.in ${MAILX} ${ARGS} -Sdot -~ -t ./t14 > ${E0} 2>&1
	cke0 14 0 ./t14 '2718917386 113'

	## (POSIX: with *ignoreeof* act as if *dot* is set)
	<./t.in ${MAILX} ${ARGS} -Snodot -Sposix -Signoreeof -t ./t15 > ${E0} 2>&1
	cke0 15 0 ./t15 '2718917386 113'

	# Check a_header_extract_ignore_field_XXX()
	<<'_EOT' ${MAILX} ${ARGS} -Snodot -t ./t16 > ${EX} 2>&1
From: a@b
MIME-Version: 2.0
Content-Type: t/p
Content-Transfer-Encoding: yz
Content-Disposition: nada
Content-ID: nope
Subject: c
Date: Tue, 06 May 2025 09:01:00 -0600
X: y

future
_EOT
	ck 16 0 ./t16 '3499493610 134' '237496042 298'

	t_epilog "${@}"
} #}}}

t_message_injections() { #{{{
	# Simple, if we need more here, place in a later vim fold!
	t_prolog "${@}"

	echo mysig > ./t.mysig

	echo some-body | ${MAILX} ${ARGS} -Smta=test://t1 \
		-Smessage-inject-head=head-inject \
		-Smessage-inject-tail="$(${cat} ./t.mysig)"'\ntail-inject' \
		ex@am.ple > ${E0} 2>&1
	cke0 1 0 ./t1 '701778583 143'

	${cat} <<-'_EOT' > ./t2.in
	From: me
	To: ex1@am.ple
	Cc: ex2@am.ple
	Subject: This subject is

	   Body, body, body me.
	_EOT
	< ./t2.in ${MAILX} ${ARGS} -t -Smta=test://t3 \
		-Smessage-inject-head=head-inject \
		-Smessage-inject-tail="$(${cat} ./t.mysig)\n"'tail-inject' \
		> ${E0} 2>&1
	cke0 3 0 ./t3 '2646789247 218'

	t_epilog "${@}"
} #}}}

t_quotes() { #{{{ Quoting (if not cmd_escapes related)
	t_prolog "$@"

	# (moved from t_reply(), keep cksums)
	JOB_MSG_ID=3
	t__x2_msg > ./.tmbox

	#{{{
	<< '__EOT' $MAILX $ARGS -Smta=test://"$MBOX" -Rf -Sescape=! -Sindentprefix=' >' ./.tmbox >./.tall 2>$E0
se indentprefix=" |" quote
reply
b1
!.
se quote=noheading quote-inject-head
reply
b2
!.
headerpick type retain cc date from message-id reply-to subject to
se quote=headers
reply
b3
!.
se quote=allheaders
reply
b4
!.
se quote-inject-head=%% quote-inject-tail=%% quote=headers
reply
b5
!.
se quote quote-inject-head=$'(%%a=%a %%d=%d %%f=%f %%i=%i %%n=%n %%r=%r)\n' \
	quote-inject-tail=$'(%%a=%a %%d=%d %%f=%f %%i=%i %%n=%n %%r=%r)\n'
reply
b6
!.
se showname datefield=%y nodatefield-markout-older indentprefix=\ :
reply
b7
!.
__EOT
	#}}}
	ck_ex0 1-estat
	$cat ./.tall >> "$MBOX"
	cke0 1 - "$MBOX" '385267528 3926'

	# quote-as-attachment, fullnames
	</dev/null $MAILX $ARGS -Rf \
		-Sescape=! \
		-S quote-as-attachment \
		-Y reply -Y yb1 -Y !. \
		-Y 'unset quote-as-attachment' \
		-Y 'reply;yb2' -Y !. \
		-Y 'set quote-as-attachment fullnames' \
		-Y ';reply;yb3' -Y !. \
		./.tmbox >./.tall 2>$E0
	cke0 2 0 ./.tall '2061651232 2575'

	# Moreover, quoting of several parts with all*
	gpmX from 'ex1@am.ple' subject for-repl body 'knodel big ball' > ./.tmbox
	ck 3 0 ./.tmbox '950738046 692'

	</dev/null $MAILX $ARGS -Rf -S pipe-text/html=@ \
		-Sescape=! -Sindentprefix=' |' \
		-Y 'set quote=allheaders' \
		-Y reply -Y !. \
		-Y 'set quote=allbodies' \
		-Y reply -Y !. \
		./.tmbox >./.tall 2>$E0
	cke0 4-nohtml - ./.tall '3329624541 1225'

	if have_feat filter-html-tagsoup; then
		xx(){
			n=$1
			ck=$2
			shift 2
			</dev/null $MAILX $ARGS -Rf "$@" \
				-Sescape=! -Sindentprefix=' |' \
				-Y 'set quote=allheaders' \
				-Y reply -Y !. \
				-Y 'set quote=allbodies' \
				-Y reply -Y !. \
				./.tmbox >./.tall 2>$E0
			cke0 $n - ./.tall "$ck"
		}
		xx 4-html '3910351069 1165'
		xx 4-html-cols '1601514628 1226' -Scols=13
	else
		t_echoskip '[!4-html{,-cols}:!FILTER_HTML_TAGSOUP]'
	fi

	if have_feat filter-quote-fold; then
		{ t__x2_msg; printf '   Few lead WS\n             Much lead WS\n'; } > ./.tmbox
		</dev/null $MAILX $ARGS -Rf \
			-Sescape=! -Sindentprefix=' |' \
			-Y 'set quote quote-fold' \
			-Y reply -Y !. \
			-Y 'set quote quote-fold=0' \
			-Y reply -Y !. \
			-Y 'set quote quote-fold=1' \
			-Y reply -Y !. \
			-Y 'set quote quote-fold=10' \
			-Y reply -Y !. \
			-Y 'set quote quote-fold=20' \
			-Y reply -Y !. \
			-Y 'set quote quote-fold=20@' \
			-Y reply -Y !. \
			-Y 'set quote quote-fold=20\ 10' \
			-Y reply -Y !. \
			-Y 'set quote quote-fold=30\ 15' \
			-Y reply -Y !. \
			-Y 'set quote quote-fold=10\ 5\ 6\ \ +' \
			-Y reply -Y !. \
			./.tmbox >./.tall 2>$E0
		cke0 5-fold - ./.tall '595108633 4781'
	else
		t_echoskip '[!5-fold:!FILTER_QUOTE_FOLD]'
	fi

	t_epilog "$@"
} #}}}

t_attachments() { #{{{
	# TODO More should be in compose mode stuff aka digmsg
	t_prolog "$@"

	# input {{{
	$cat <<'_EOT' > ./tx.box
From steffen Sun Feb 18 02:48:40 2018
Date: Sun, 18 Feb 2018 02:48:40 +0100
To:
Subject: m1
User-Agent: s-nail v14.9.7


From steffen Sun Feb 18 02:48:42 2018
Date: Sun, 18 Feb 2018 02:48:42 +0100
To:
Subject: m2
User-Agent: s-nail v14.9.7


_EOT
	$cat <<'_EOT' > ./tx2.box
From steffen Mon Nov 24 21:55:14 2025
Date: Mon, 24 Nov 2025 21:55:14 +0100
To:
Subject: m3

From a

From steffen Mon Nov 24 21:55:16 2025
Date: Mon, 24 Nov 2025 21:55:16 +0100
To:
Subject: m4

From steffen Mon Nov 24 21:55:16 2025.

_EOT
	echo att1 > ./tx.a1
	printf 'att2-1\natt2-2\natt2-4\n' > ./'tx a2'
	printf 'att3-1\natt3-2\natt3-4\n' > ./txa3
	printf 'att4-1\natt4-2\natt4-4\n' > './tx a4'
	#}}}

	#{{{
	<<'_EOT' $MAILX $ARGS -Sescape=! -Smta=test://t1 \
		-a ./tx.a1 -a './tx a2' \
		-s attachment-test \
		ex@am.ple > ./t2 2>$E0
!@  ./txa3			 		 "./tx a4"		 		  ""
!p
!@
	./txa3
 "./tx a2"

!p
!.
_EOT
	#}}}
	cke0 1 0 ./t1 '175118512 650'
	ck 2 - ./t2 '3897935448 734'

	#{{{
	$cat <<'_EOT' | $MAILX $ARGS -Sescape=! -Smta=test://t3 -Rf ./tx.box > ./t4 2>$E0
mail ex@amp.ple
!s This the subject is
!@  ./txa3	 	 	"#2"	 	 "./tx a4"	 	 	  "#1"	""
!p
!@
	"./tx a4"
 "#2"

!p
!.
		mail ex@amp.ple
!s Subject two
!@  ./txa3	 	 	"#2"	 	 "./tx a4"		  "#1"	""
!p
!@

!p
!.
		mail ex@amp.ple
!s Subject three
!@  ./txa3 ""   "#2" ""  "./tx a4"   ""  "#1" ""
!p
!@
 ./txa3

!p
!.
		mail ex@amp.ple
!s Subject Four
!@  ./txa3		""   "#2"	 ""  "./tx a4"   ""		  "#1"	""
!p
!@
 "#1"

!p
!.
		mail ex@amp.ple
!s Subject Five
!@
 "#2"

!p
!.
_EOT
	#}}}
	cke0 3 0 ./t3 '45059832 2341'
	ck 4 - ./t4 '2071033724 1930'

	#{{{
	<<'_EOT' $MAILX $ARGS -Sescape=! -Smta=test://t5 -Rf ./tx.box > ./t6 2>$E0
mail ex@amp.ple
!s Subject One
!@ "#."
Body one.
!p
!.
from 2
mail ex@amp.ple
!s Subject Two
!@
		"#."

Body two.
!p
!.
reply 1 2
!@ "#."
!p
!.
!@
"#."

!p
!.
_EOT
	#}}}
	cke0 5 0 ./t5 '35531411 2320'
	ck 6 - ./t6 '1210753005 508'

	##

	# Content-ID:
	</dev/null $MAILX $ARGS -Smta=test \
		-Sstealthmua=noagent -Shostname \
		-a ./tx.a1 -a './tx a2' \
		-a ./txa3 -a './tx a4' \
		-s Y \
		ex@am.ple > ./t7 2>$E0
	cke0 7 0 ./t7 '1809232322 1416'

	# input charset
	</dev/null $MAILX $ARGS -Smta=test -Sttycharset=utf8 \
		-a ./tx.a1=ascii -a './tx a2'=LATin1 \
		-a ./txa3=UTF-8 -a './tx a4'=- \
		-s Y \
		ex@am.ple > ./t8 2>$E0
	cke0 8 0 ./t8 '1413564432 945'

	# input+output charset, no iconv
	</dev/null $MAILX $ARGS -Smta=test \
		-a ./tx.a1=ascii#- -a './tx a2'=LATin1#- \
		-a ./txa3=UTF-8#- -a './tx a4'=utf8#- \
		-s Y \
		ex@am.ple > ./t9 2>$E0
	cke0 9 0 ./t9 '1328722137 946'

	if have_feat iconv; then
		printf 'ein \303\244ffchen und ein pferd\n' > ./txa10
		if (< ./tx.a1 iconv -f iso-8859-1 -t utf8) >/dev/null 2>&1; then
			</dev/null $MAILX $ARGS --set mta=test \
				--set stealthmua=noagent --set hostname \
				--attach ./tx.a1=-#utf8 \
				--attach ./txa10=utf8#iso-8859-1 \
				--subject Y \
				ex@am.ple > ./t10 2>$E0
			cke0 10 0 ./t10 '3571320489 989'
		else
			t_echoskip '[!10:ICONV/iconv(1):missing conversion(1)]'
		fi
	else
		t_echoskip '[!10:!ICONV]'
	fi

	# `mimetype' "handler-only" type-marker not matched for types
	</dev/null $MAILX $ARGS -Smta=test \
		-s Y \
		-Y '~:unmimetype *' \
		-Y '~:mimetype ? application/yeye txa3' \
		-Y '~:mimetype ?only-handler application/nono txa3' \
		-Y '~@ ./txa3' \
		ex@am.ple > ./t11 2>$E0
	cke0 11 0 ./t11 '334854921 459'

	# default conv with ! base64 enforcement, too
	printf 'one line\012' > ./tcnv
	ck cnv-1.0 - ./tcnv '665489461 9'

	< ./tcnv $MAILX $ARGS -Smta=test -a ./tcnv t@t > ./tcnv-1.1 2>$E0
	cke0 cnv-1.1 0 ./tcnv-1.1 '3049784352 573'
	< ./tcnv $MAILX $ARGS -Smta=test -a ./tcnv=# t@t > ./tcnv-1.2 2>$E0
	cke0 cnv-1.2 0 ./tcnv-1.2 '3049784352 573'
	< ./tcnv $MAILX $ARGS -Smta=test -a ./tcnv=-# t@t > ./tcnv-1.3 2>$E0
	cke0 cnv-1.3 0 ./tcnv-1.3 '3049784352 573'
	< ./tcnv $MAILX $ARGS -Smta=test -a ./tcnv=#- t@t > ./tcnv-1.4 2>$E0
	cke0 cnv-1.4 0 ./tcnv-1.3 '3049784352 573'
	< ./tcnv $MAILX $ARGS -Smta=test -a ./tcnv=-#- t@t > ./tcnv-1.5 2>$E0
	cke0 cnv-1.5 0 ./tcnv-1.5 '3049784352 573'
	</dev/null $MAILX $ARGS -Y 'write;xit' -Rf ./tcnv-1.5 > ./tcnv-1.5.verify 2>$E0
	cke0 cnv-1.5.verify 0 ./tcnv-1.5.verify '3289363155 36'
	ck cnv-1.5.write - ./tcnv#1.2 '665489461 9'

	< ./tcnv $MAILX $ARGS -Smta=test -a ./tcnv=!# t@t > ./tcnv-1.6 2>$E0
	cke0 cnv-1.6 0 ./tcnv-1.6 '1770868129 611'
	< ./tcnv $MAILX $ARGS -Smta=test -a ./tcnv=!-# t@t > ./tcnv-1.7 2>$E0
	cke0 cnv-1.7 0 ./tcnv-1.7 '1770868129 611'
	< ./tcnv $MAILX $ARGS -Smta=test -a ./tcnv=#!- t@t > ./tcnv-1.8 2>$E0
	cke0 cnv-1.8 0 ./tcnv-1.8 '1770868129 611'
	< ./tcnv $MAILX $ARGS -Smta=test -a ./tcnv=-#!- t@t > ./tcnv-1.9 2>$E0
	cke0 cnv-1.9 0 ./tcnv-1.9 '1770868129 611'
	</dev/null $MAILX $ARGS -Y 'write;xit' -Rf ./tcnv-1.9 > ./tcnv-1.9.verify 2>$E0
	cke0 cnv-1.9.verify 0 ./tcnv-1.9.verify '3289363155 36'
	ck cnv-1.9.write - ./tcnv#1.2#1.2 '665489461 9'

	printf 'one line\015\012' > ./tcnv
	ck cnv-2.0 - ./tcnv '3312016702 10'

	< ./tcnv $MAILX $ARGS -Smta=test -a ./tcnv t@t > ./tcnv-2.1 2>$E0
	cke0 cnv-2.1 0 ./tcnv-2.1 '963951735 675'
	< ./tcnv $MAILX $ARGS -Smta=test -a ./tcnv=# t@t > ./tcnv-2.2 2>$E0
	cke0 cnv-2.2 0 ./tcnv-2.2 '963951735 675'
	< ./tcnv $MAILX $ARGS -Smta=test -a ./tcnv=-# t@t > ./tcnv-2.3 2>$E0
	cke0 cnv-2.3 0 ./tcnv-2.3 '963951735 675'
	< ./tcnv $MAILX $ARGS -Smta=test -a ./tcnv=#- t@t > ./tcnv-2.4 2>$E0
	cke0 cnv-2.4 0 ./tcnv-2.3 '963951735 675'
	< ./tcnv $MAILX $ARGS -Smta=test -a ./tcnv=-#- t@t > ./tcnv-2.5 2>$E0
	cke0 cnv-2.5 0 ./tcnv-2.5 '963951735 675'
	</dev/null $MAILX $ARGS -Y 'write;xit' -Rf ./tcnv-2.5 > ./tcnv-2.5.verify 2>$E0
	cke0 cnv-2.5.verify 0 ./tcnv-2.5.verify '3289363155 36'
	ck cnv-2.5.write - ./tcnv#1.2#1.2#1.2 '3312016702 10'

	< ./tcnv $MAILX $ARGS -Smta=test -a ./tcnv=!# t@t > ./tcnv-2.6 2>$E0
	cke0 cnv-2.6 0 ./tcnv-2.6 '3458846618 666'
	< ./tcnv $MAILX $ARGS -Smta=test -a ./tcnv=!-# t@t > ./tcnv-2.7 2>$E0
	cke0 cnv-2.7 0 ./tcnv-2.7 '3458846618 666'
	< ./tcnv $MAILX $ARGS -Smta=test -a ./tcnv=#!- t@t > ./tcnv-2.8 2>$E0
	cke0 cnv-2.8 0 ./tcnv-2.8 '3458846618 666'
	< ./tcnv $MAILX $ARGS -Smta=test -a ./tcnv=-#!- t@t > ./tcnv-2.9 2>$E0
	cke0 cnv-2.9 0 ./tcnv-2.9 '3458846618 666'
	</dev/null $MAILX $ARGS -Y 'write;xit' -Rf ./tcnv-2.9 > ./tcnv-2.9.verify 2>$E0
	cke0 cnv-2.9.verify 0 ./tcnv-2.9.verify '3289363155 36'
	ck cnv-2.9.write - ./tcnv#1.2#1.2#1.2#1.2 '3312016702 10'

	# From_ quoting <> *mime-encoding* {{{
	$cat <<'_EOT' | $MAILX $ARGS -Sescape=! -Smta=test://tenc-1-out -Rf ./tx2.box > ./tenc-1 2>$E0
se mime-encoding=qp
mail e@x.y
!s S1
From steffen Mon Nov 24 22:10:35 2025
!@ '#1' '#2'
!.
se mime-encoding=8b
mail e@x.y
!s S2
From steffen Mon Nov 24 22:21:23 2025
!@\#1 \#2
!.
se mime-encoding=b64
mail e@x.y
!s S2
From steffen Mon Nov 24 22:21:49 2025
!@\#1 \#2
!.
_EOT
	#}}}
	cke0 enc-1 0 ./tenc-1 '45059832 2341'
	ck enc-1-out - ./tenc-1-out '2071033724 1930'

	t_epilog "$@"
} #}}}

t_rfc2231() { #{{{
	# (after attachments) 
	t_prolog "$@"

	t1="ma'ger.txt"
	t2="mä'ger.txt"
	t3='diet\ is \curd.txt'
	t4='diet "is" curd.txt'
	t5=höde-tröge.txt
	t6=höde__tröge__müde__dätte__hätte__vülle__gülle__äse__äße__säuerliche__kräuter__österliche__grüße__mäh.txt
	t7=höde__tröge__müde__dätte__hätte__vuelle__guelle__aese__aesse__sauerliche__kräuter__österliche__grüße__mäh.txt
	t8=hööööööööööööööööö_nöööööööööööööööööööööö_düüüüüüüüüüüüüüüüüüü_bäääääääääääääääääääääääh.txt
	t9=✆✆✆✆✆✆✆✆✆✆✆✆✆✆✆✆✆✆✆✆✆✆✆✆.txt
	t10='Averte faciem tuam a peccatis meis: et omnes iniquitates meas dele. Cor mundum crea in me, Deus: et spiritum rectum innova in visceribus meis.txt'
	(
		mkdir ./ttt || exit 1
		cd ./ttt || exit 2

		> "$t1"
		> "$t2"
		> "$t3"
		> "$t4"
		> "$t5"
		> "$t6"
		> "$t7"
		> "$t8"
		> "$t9"
		> "$t10"
	)

	echo bla | $MAILX $ARGS $ADDARG_UNI \
		-a "./ttt/$t1" -a "./ttt/$t2" -a "./ttt/$t3" -a "./ttt/$t4" -a ./ttt/"$t5" \
		-a ./ttt/"$t6" -a "./ttt/$t7" -a ./ttt/"$t8" -a ./ttt/"$t9" -a ./ttt/"$t10" \
		./t1 >$E0 2>&1
	cke0 1 0 ./t1 '581890207 3426'

	echo bla | $MAILX $ARGS $ADDARG_UNI \
		-S charset-7bit=not-ascii \
		-a "./ttt/$t1" -a "./ttt/$t2" -a "./ttt/$t3" -a "./ttt/$t4" -a ./ttt/"$t5" \
		-a ./ttt/"$t6" -a "./ttt/$t7" -a ./ttt/"$t8" -a ./ttt/"$t9" -a ./ttt/"$t10" \
		./t1-notascii >$E0 2>&1
	cke0 1-notascii 0 ./t1-notascii '2517219442 3487'

	# `resend' test, reusing $MBOX
	printf "Resend ./t2\nx\n" | $MAILX $ARGS -Rf ./t1 >$E0 2>&1
	cke0 2 0 ./t2 '581890207 3426'

	printf "resend ./t3\nx\n" | $MAILX $ARGS -Rf ./t1 >$E0 2>&1
	cke0 3 0 ./t3 '3123904690 3471'

	#{{{ And a primitive test for reading messages with invalid parameters
	$cat << '_EOT' > ./t.inv
From a@b.invalid Wed May 15 12:43:00 2018
MIME-Version: 1.0
Content-Type: multipart/mixed; boundary="1"

This is a multi-part message in MIME format.
--1
Content-Type: text/plain; charset=UTF-8
Content-Transfer-Encoding: quoted-printable
Content-Disposition: inline; filename*2="em"; du*0="a";du*1="b";	filename*1="on";

fo
--1
Content-Type: text/plain; name*0="no"; name*1="me"
Content-Transfer-Encoding: 7bit

ba
--1--

From a@b.invalid Wed May 15 12:43:00 2018
MIME-Version: 1.0
Content-Type: multipart/mixed; boundary="2"

This is a multi-part message in MIME format.
--2
Content-Type: text/plain; charset=UTF-8; name*17="on"; name*18="em"
Content-Transfer-Encoding: quoted-printable

fo
--2
Content-Type: text/plain
Content-Transfer-Encoding: 7bit
Content-Disposition: inline;
	;
 filename*499="me";
  filename*0="no";

ba
--2--

From a@b.invalid Wed May 15 12:43:00 2018
MIME-Version: 1.0
Content-Type: multipart/mixed; boundary="3"

This is a multi-part message in MIME format.
--3
Content-Type: text/plain; charset=UTF-8
Content-Disposition: inline;
 filename*0="on";
 filename*500000000000="em";
Content-Transfer-Encoding: quoted-printable

fo
--3
Content-Type:text/plain;name*20="e";du*0="a";name*18="m";du*1="b";name*18="z";du*2="c";name*14="n";du*3="d";name*16="o";
Content-Transfer-Encoding: 7bit
Content-Disposition: inline;

ba
--3--
_EOT
	#}}}
	printf '\\#
		\\headerpick type ignore Content-Type Content-Disposition
		\\type 1 2 3
		\\xit
		' | $MAILX $ARGS -Rf ./t.inv > ./t4 2>$EX
	ck 4 0 ./t4 '2451879567 885' '3379123107 535'

	t_epilog "$@"
} #}}}

t_mimetype() { #{{{
	t_prolog "${@}"

	tmt='#
mimetype text/x-unix-readme README INSTALL TODO COPYING NEWS
mimetype application/x-tar-gz tgz tar.gz
mimetype application/x-ma-tar-gz ma.tar.gz
mimetype application/x-x-ma-tar-gz x.ma.tar.gz
mimetype application/x-fun x.tar
mimetype ?h application/x-xfun x
mimetype application/x-tar  tar
mimetype application/gzip	tgz gz emz
'

	# It prepends
	{ printf 'mimetype\nxit\n' | ${MAILX} -Y "${tmt}" ${ARGS} | ${sed} '9,$d' > ./t1; } 2>${E0}
	cke0 1 0 ./t1 '2444776365 334'

	# It classifies
	tfs='README x.gz x.ma.tar.gz x.tar x.tar.gz y.x.ma.tar.gz .x .x.ma.tar.gz .x.tar y.x.tar x.x NEWS'
	for f in ${tfs}; do printf '' > ./${f}; done

	printf 'm ./t2\nLine1\n~@ %s\n~.\nxit' "${tfs}" | ${MAILX} -Y "${tmt}" ${ARGS} > ${E0} 2>&1
	cke0 2 0 ./t2 '3012229910 2047'

	# Cache management
	printf '#!%s\n%s | %s '"'2,"'$'"d'"' >> ./t4 2>&1\n' \
		"${SHELL}" "${cat}" "${sed}" > ./t3p.sh
	chmod 0755 ./t3p.sh
	printf 'application/boom peng' > ./t3mt

	${MAILX} ${ARGS} -S PAGER=./t3p.sh -Y "${tmt}" -Y '#
echo 1
unmimetype application/gzip text/x-unix-readme application/x-fun *
echo 2
;mimetype;echo 3;mimetype text/au AU;echo 4;mimetype text/au AU2;
echo 5;mimetype;echo 6;unmimetype text/au;echo 7;mimetype
echo 8;mimetype text/au AU;echo 9;mimetype text/au AU2;echo 10;mimetype
echo 11;unmimetype *;echo 12;mimetype;
echo 13;unmimetype reset # (re-) allow cache init
echo 14;set mimetypes-load-control=f=./t3mt;set crt=0;mimetype;unset crt
echo 15;unmimetype application/booms;echo 16;unmimetype application/boom;echo x
' \
			> ./t3 2>${EX}
	ck 3 0 ./t3 '1840582819 265' '1306348135 57'
	ck 4 - ./t4 '3643354701 32'

	# Note: further type-marker stuff is done in t_pipe_handlers()!

	t_epilog "${@}"
} #}}}

t_mime_types_load_control() { #{{{
	t_prolog "${@}"

	${cat} <<'_EOT' > ./t.mts1
? application/mathml+xml mathml
_EOT
	${cat} <<'_EOT' > ./t.mts2
? x-conference/x-cooltalk ice
   ?t aga-aga aga
? application/aga-aga aga
_EOT
	${cat} <<'_EOT' > ./t.mts1.mathml
   <head>nonsense ML</head>
_EOT
	${cat} <<'_EOT' > ./t.mts2.ice
   Icy, icy road.
_EOT
	printf 'of which the crack is coming soon' > ./t.mtsx.doom
	printf 'of which the crack is coming soon' > ./t.mtsx.aga

	<< '__EOT' ${MAILX} ${ARGS} -Smimetypes-load-control=f=./t.mts1,f=./t.mts2 > ./t1 2>${EX}
m ./t1_2-x
         Schub-di-du
~@ ./t.mts1.mathml
~@ ./t.mts2.ice
~@ ./t.mtsx.doom
~@ ./t.mtsx.aga
~.
File ./t1_2-x
from*
type
xit
__EOT
	ck_ex0 1-estat
	${cat} ./t1_2-x >> ./t1
	ck 1 - ./t1 '2084524398 2315' '2706464282 93'

	echo type | ${MAILX} ${ARGS} -R -Smimetypes-load-control=f=./t.mts1,f=./t.mts3 -f ./t1_2-x > ./t2 2>${EX}
	ck 2 0 ./t2 '1121731582 1097' '1623174727 82'

	t_epilog "${@}"
} #}}}
#}}}

# Around state machine, after basics {{{
t_alternates() { #{{{
	t_prolog "$@"

	#{{{
	<< '__EOT' $MAILX $ARGS -Smta=test://t1 > ./t2 2>$EX
commandalias x ec '"$?/$^ERRNAME"'
commandalias y ec '"$?/$^ERRNAME <$rv>"'
ec --0
alt;x
alt a1@b1 a2@b2 a3@b3;x
alt;x
>rv alt;y

ec --1
unalt a2@b2
>rv alt;y
unalt a3@b3
>rv alt;y
unalt a1@b1
>rv alt;y

ec --2
unalt *
alt a1@b1 a2@b2 a3@b3
unalt a3@b3
>rv alt;y
unalt a2@b2
>rv alt;y
unalt a1@b1
>rv alt;y

ec --3
alt a1@b1 a2@b2 a3@b3
unalt a1@b1
>rv alt;y
unalt a2@b2
>rv alt;y
unalt a3@b3
>rv alt;y

ec --4
unalt *
alt a1@b1 a2@b2 a3@b3
unalt *
>rv alt;y

#> ali<>metoo<>alternates; (metoo now implied in bcc)
a t a1@b1 a1@c1 a1@d1
a c a2@b2
a b a3@b3 a3@c3 a3@d3

ec --5
unalt *
alt a1@c1 a1@d1 a2@b2 a3@b3 a3@c3 a3@d3
m t
~s 1 only a1@b1 + bcc
~c c
~b b
~r - '_EOT'
 Body
 1 is!
_EOT
~.

ec --6
unalt *
alt a1@c1 a2@b2 a3@b3
m t
~s a1@b1 a1@d1 + bcc
~c c
~b b
~r - '_EOT'
 Body
 2 is!
_EOT
~.

ec --7
se allnet
m t a@a
~s allnet: all / a@a + bcc
~c c
~b b
~r - '_EOT'
 Body
 3 is!
_EOT
~.

una t c b
#< ali<>metoo<>alternates

ec --10
unalt *
alt a1@b1;x
>rv alt;y
alt a2@b2;x
>rv alt;y
alt a3@b3;x
>rv alt;y
alt a4@b4;x
>rv alt;y

unalt *
>rv alt;y

ec --11
se posix
alt a1@b1 a2@b2;x
>rv alt;y
alt a3@b3 a4@b4;x
>rv alt;y
__EOT
	#}}}
	ck 1 0 ./t1 '2006595054 504'
	ck 2 - ./t2 '4293159449 505' '916462554 132'

	#{{{ Automatic ones, also from cmdline (freezing+)
	$cat << '__EOT' > ./t3_5-in
From trouble-report@desy  Wed Jun  6 20:19:28 2018
Date: Wed, 06 Jun 2018 19:58:02 +0200
From: a@b.org, b@b.org, c@c.org
Sender: a@b.org
To: b@b.org
Cc: a@b.org, c@c.org
Subject: test
Message-ID: <20180606175802.dw-cn%a@b.org>

sultry

__EOT

	<< '__EOT' $MAILX $ARGS -Smta=test://t3 -Sescape=! \
		-S from=a@b.org,b@b.org,c@c.org -S sender=a@b.org \
		-Rf ./t3_5-in > ./t4 2>$E0
reply
!^h rem to
!^h r cc
!^h r subject
!^h ins to b@b.org
!^h i cc "a@b.org  b@b.org c@c.org"
my body
!.
__EOT
	#}}}
	ck 3 0 ./t3 '917782413 299'
	cke0 4 - ./t4 '3604001424 44'

	# same, per command
	<< '__EOT' $MAILX $ARGS -Smta=test://t5 -Sescape=! -Rf ./t3_5-in > ./t6 2>$E0
se from=a@b.org,b@b.org,c@c.org sender=a@b.org
reply
!^h rem to
!^h r cc
!^h r subject
!^h ins to b@b.org
!^h i cc "a@b.org  b@b.org c@c.org"
my body
!.
__EOT
	ck 5 0 ./t5 '917782413 299'
	cke0 6 - ./t6 '3604001424 44'

	# And more, with/out -r (and that Sender: vanishes as necessary)
	# TODO -r should be the Sender:, which should automatically propagate to
	# TODO From: if possible and/or necessary.  It should be possible to
	# TODO suppress -r stuff from From: and Sender:, but fallback to special
	# TODO -r arg as appropriate.
	# TODO For now we are a bit messy

	</dev/null $MAILX $ARGS -Smta=test://t7 -s '-Sfrom + -r ++ test' \
		-c a@b.example -c b@b.example -c c@c.example \
		-S from=a@b.example,b@b.example,c@c.example \
		-S sender=a@b.example \
		-r a@b.example b@b.example ./t8 >./t9 2>$E0
	ck 7 0 ./t7 '683070437 201'
	ck 8 - ./t8 '683070437 201'
	ck0e0 9 - ./t9

	</dev/null $MAILX $ARGS -Smta=test://t10 -s '-Sfrom + -r ++ test' \
		-c a@b.example -c b@b.example -c c@c.example \
		-S from=a@b.example,b@b.example,c@c.example \
		-S sender=a2@b.example \
		-r a@b.example b@b.example ./t11 >./t12 2>$E0
	ck 10 0 ./t10 '1590152680 222'
	ck 11 - ./t11 '1590152680 222'
	ck0e0 12 - ./t12

	</dev/null $MAILX $ARGS -Smta=test://t13 -s '-Sfrom + -r ++ test' \
		-c a@b.example -c b@b.example -c c@c.example \
		-S from=a@b.example,b@b.example,c@c.example \
		-S sender=a@b.example \
		b@b.example >./t14 2>$E0
	ck 13 0 ./t13 '2530102496 273'
	ck0e0 14 - ./t14

	t_epilog "$@"
} #}}}

t_cmd_escapes() { #{{{
	t_prolog "$@"

	echo 'included file' > ./t.txt
	{ t__x1_msg && t__x2_msg && t__x3_msg &&
		gpm from 'ex4@am.ple' sub sub4 &&
		gpm from 'eximan <ex5@am.ple>' sub sub5 &&
		gpmX from 'ex6@am.ple' sub sub6 body 'big kno del'; } > ./t.mbox
	ck 1 - ./t.mbox '2263076467 2198'

	# ~@ is tested with other attachment stuff, ~^ in compose_edits,digmsg,compose_hooks
	#{{{
	$cat << '__EOT' > ./t2.in
se Sign=SignVar sign=signvar DEAD=./t.txt forward-inject-head quote-inject-head
headerpick type retain Subject
headerpick forward retain Subject To from
reply 2
!!1 Not escaped.  And shell test last, right before !..
!:ec 1
!:   ec 2 only echoed via colon
!:ec 2:$?/$^ERRNAME
!_  ec 3 only echoed via underscore
!:ec 3:$?/$^ERRNAME
!< ./t.txt
!:ec 4:$?/$^ERRNAME
!<! echo 5 shell echo included
!:ec 5:$?/$^ERRNAME
!| echo 6 pipecmd-pre; cat; echo 6 pipecmd-post
!:ec 6:$?/$^ERRNAME
7 and 8 are ~A and ~a:
!A
!:ec 7:$?/$^ERRNAME
!a
!:ec 8:$?/$^ERRNAME
!b 9 added ~b cc <ex1@am.ple>
!:ec 9:$?/$^ERRNAME
!c 10 added ~c c <ex2@am.ple>
!:ec 10:$?/$^ERRNAME
11 next ~d / $DEAD
!d
!:ec 11:$?/$^ERRNAME
12: ~F
!F
!:ec 12:$?/$^ERRNAME
13: ~F 1 3
!F 1 3
!:ec 13:$?/$^ERRNAME
!F 1000
!:ec 13-1:$?/$^ERRNAME; se posix
14: ~f (headerpick: subject)
!f
!:ec 14:$?/$^ERRNAME; uns posix forward-inject-head quote-inject-head
14.1: ~f (!posix: injections; headerpick: subject to)
!f
!:ec 14.1:$?/$^ERRNAME; se forward-add-cc
14.2: ~f (!posix: headerpick: subject to; forward-add-cc adds mr3)
!f 3
!:ec 14.2:$?/$^ERRNAME; se fullnames
14.3: ~f (!posix: headerpick: subject to from; forward-add-cc adds mr1 fullnames)
TODO ~f etc do not honour fullnames!
!f 1
!:ec 14.3:$?/$^ERRNAME; se nofullnames noforward-add-cc posix
15: ~f 1
!f 1
!:ec 15:$?/$^ERRNAME
15.5: nono: ~H, ~h
!H
!:ec 15.5-1:$?/$^ERRNAME
!h
!:ec 15.5-2:$?/$^ERRNAME
16, 17: ~I Sign, ~i Sign
!I Sign
!:ec 16:$?/$^ERRNAME
!i Sign
!:ec 17:$?/$^ERRNAME
18: ~M
!M
!:ec 18:$?/$^ERRNAME # XXX forward-add-cc: not expl. tested
19: ~M 1
!M 1
!:ec 19:$?/$^ERRNAME
20: ~m
!m
!:ec 20:$?/$^ERRNAME # XXX forward-add-cc: not expl. tested
21: ~m 3
!m 3
!:ec 21:$?/$^ERRNAME
!: # Initially ~Q was _exactly_ like
28,29 nothing, 30-34: ~Q
!:ec quote=<$quote>
30: ~Q
!Q
!:ec 30:$?/$^ERRNAME
31: ~Q 1 3
!Q 1 3
!:ec 31:$?/$^ERRNAME
set quote-inject-head quote-inject-tail indentprefix
!:se quote-inject-head=%a quote-inject-tail=--%r
32: ~Q
!Q
!:ec 32:$?/$^ERRNAME
set noquote-inject-head noquote-inject-tail quote-add-cc
!:se noquote-inject-head noquote-inject-tail quote-add-cc
33: ~Q 4
!Q 4
!:ec 33:$?/$^ERRNAME
set fullnames
!:se fullnames
34: ~Q 5
!Q 5
!:ec 34:$?/$^ERRNAME
unset fullnames, quote stuff
!:uns quote quote-add-cc fullnames
22: ~R ./t.txt
!R ./t.txt
!:ec 22:$?/$^ERRNAME
23: ~r ./t.txt
!r ./t.txt
!:ec 23:$?/$^ERRNAME
!:se i='x y z'
23.1: ~r - _EOT
!r - _EOT
l1
$i
l3
_EOT
!:ec 23.1:$?/$^ERRNAME
23.2: ~r - '_EOT'
!r - '_EOT'
l1
$i
l3
_EOT
!:ec 23.2:$?/$^ERRNAME
23.3: ~r - -_EOT
!r - -_EOT
	l1
		$i
			l3
_EOT
!:ec 23.3:$?/$^ERRNAME
23.4: ~r - '-_EOT'
!r - '-_EOT'
	l1
		$i
			l3
_EOT
!:ec 23.4:$?/$^ERRNAME
!:# TODO 23.[56]: n_SHEXP_PARSE_SCOPE_CAPSULE not yet honoured
!:se i=11; vpospar se d o h
23.5: ~< - -_EOT NUTS
!< - -_EOT
	l1
		"$i" i	am  "ya" '$i'  no  '$((i = i + 1 + 1))', or "$@",  or $@, or $'a\tb'
			l3
_EOT
!:ec 23.5:$?/$^ERRNAME
23.6: ~R - -_EOT NUTS
!R - -_EOT
	l1
		"$i" i	am  "ya" '$i'  no  '$((i = i + 1 + 1))', or "$@",  or $@, or $'a\tb'
			l3
_EOT
!:ec 23.6:$?/$^ERRNAME
24: ~s this new subject
!s 24 did new ~s ubject
!:ec 24:$?/$^ERRNAME
!t 25 added ~t o <ex3@am.ple>
!:ec 25:$?/$^ERRNAME
26.1: ~U
!U
!:ec 26.1:$?/$^ERRNAME
26.2: ~U 1
!U 1
!:ec 26.2:$?/$^ERRNAME # XXX forward-add-cc: not expl. tested
27.1: ~u
!u
!:ec 27.1:$?/$^ERRNAME
27.2: ~u 1
!u 1
!:ec 27.2:$?/$^ERRNAME # XXX forward-add-cc: not expl. tested
and i ~w rite this out to ./t3
!w ./t3
!:ec i ~w:$?/$^ERRNAME bang-data<$bang-data>
!:se x=$escape;set escape=~
~!echo shell command output
~:ec shell:$?/$^ERRNAME bang-data<$bang-data>
~!echo no_!_bang\!
~:ec shell:$?/$^ERRNAME bang-data<$bang-data>
~:se bang
~!echo NO-!-BANG\!
~:ec shell:$?/$^ERRNAME bang-data<$bang-data>
~!echo no=!=bang\!
~:ec shell:$?/$^ERRNAME bang-data<$bang-data>
~:se nobang escape=$x
50:F
!F 6
!:ec 50 was F:$?/$^ERRNAME
51:f
!f 6
!:ec 51 was f:$?/$^ERRNAME
52:M
!M 6
!:ec 52 was M:$?/$^ERRNAME
53:m
!m 6
!:ec 53 was m:$?/$^ERRNAME; se quote
54:Q
!Q 6
!:ec 54 was Q:$?/$^ERRNAME
55:U
!U 6
!:ec 55 was U:$?/$^ERRNAME
56:u
!u 6
!:ec 56 was u:$?/$^ERRNAME
Line \
	escaping \
	 	  	   works
!: ec 100 \
	Line \
	  	  escaping \
works
!.
__EOT
	#}}}

	< t2.in $MAILX $ARGS -Rf -Sescape=! -Sindentprefix=' |' \
		-Smta=test://t2-nohtml -S pipe-text/html=@ ./t.mbox >./t2-x 2>$EX
	ck_ex0 2-estat
	$cat ./t2-x >> t2-nohtml
	ck 2-nohtml - ./t2-nohtml '1798962421 8672' '1816134272 103'
	ck 3-nohtml - ./t3 '1327297557 4917'

	if have_feat filter-html-tagsoup; then
		> ./t3
		< t2.in $MAILX $ARGS -Rf -Sescape=! -Sindentprefix=' |' \
			-Smta=test://t2-html ./t.mbox >./t2-x 2>$EX
		ck_ex0 2-html-estat
		$cat ./t2-x >> t2-html
		ck 2-html - ./t2-html '2767187033 8612' '1816134272 103'
		ck 3-html - ./t3 '1327297557 4917'

		> ./t3
		< t2.in $MAILX $ARGS -Rf -Sescape=! -Sindentprefix=' |' -Scols=11 \
			-Smta=test://t2-html-cols ./t.mbox >./t2-x 2>$EX
		ck_ex0 2-html-cols-estat
		$cat ./t2-x >> t2-html-cols
		ck 2-html-cols - ./t2-html-cols '1636985055 8928' '1816134272 103'
		ck 3-html-cols - ./t3 '1585159009 5147'
	else
		t_echoskip '[!{2,3}-html{,-cols}:!FILTER_HTML_TAGSOUP]'
	fi

	#{{{ Simple return/error value after *expandaddr* failure test
	<< '__EOT' $MAILX $ARGS -Smta=test://t4 -Sescape=! -s testsub one@to.invalid >./t5 2>$EX
body
!:ec --one
!s This a new subject is
!:se expandaddr=-name
!t two@to.invalid
!:ec $?/$^ERRNAME
!:ec --two
!c no-name-allowed
!:ec $?/$^ERRNAME
!c one@cc.invalid
!:ec $?/$^ERRNAME
!:ec --three
!:alias abcc one@bcc.invalid
!b abcc
!:ec $?/$^ERRNAME
!:se expandaddr=+addr
!b abcc
!:ec $!/$?/$^ERRNAME
!.
__EOT
	#}}}
	ck 4 0 ./t4 '3422189437 200'
	ck 5 - ./t5 '1818580177 59' '3860094852 183'

	# Modifiers and whitespace indulgence; first matches t_eval():1
	#{{{
	# (<< redirect suffix for Solaris xpg4/bin/sh)
	$MAILX $ARGS -Smta=test://t7 -Sescape=! -s testsub one@to.invalid >./t6 2>$EX << '__EOT'

body
!:se i=du
!:ec 1:
! : ec $i
!	:	ec '$i'
!$:ec '$i'
!:ec 2:
!:ec "\"'$i'\""
!$:ec "\"'$i'\""
!$$:ec "\"'$i'\""
!	  $	$	$	$ : ec "\"'$i'\""
! :ec one
!		  <./t.nosuch
!				 :ec two
!	 :		 se i=./t.nosuch
!	  -	  $	 <			$i
!:ec three
!	 :		 se errexit
!	  -	$	<	 $i
!-$: ec four
!$<		./t.nosuch
!:ec three
__EOT
	#}}}
	ck 6 4 ./t6 '892731775 136' '472073999 207'
	[ -f ./t7 ]; ck_exx 7

	<< '_EOT' $MAILX $ARGS -Smta=test://t9 -Sescape=! -s s a@b >./t8 2>$EX
!:ec 0
!:ec 1;=99;ec 2
!-:ec 3;=99;ec 4
!-:=99;ec 5
!:ec 6;ignerr =99;ec 7
!:se errexit
!-:=99;ec 8
!:ec 9;ignerr =99;ec 10
!:ec 11; =99;ec 12
!:ec 13
_EOT
	ck 8 5 ./t8 '314459458 18' '253314546 512'
	[ -f ./t9 ]; ck_exx 9

	# `~x'/`~q' ok
	<< '_EOT' $MAILX $ARGS -Smta=test://txq.mbox -Sescape=! -Ssave -SDEAD=txq-1-dead > ./txq-1 2>$E0
ec g1
mail t@o
!:se i=1
!i i
!x
ec g2
_EOT
	cke0 xq-1 0 ./txq-1 '1870974669 6'
	[ -f ./txq.mbox ]; ck_exx xq-1-mbox
	[ -f ./txq-1-dead ]; ck_exx xq-1-dead

	<< '_EOT' $MAILX $ARGS -Smta=test://txq.mbox -Sescape=! -Ssave -SDEAD=txq-2-dead > ./txq-2 2>$E0
ec g1
mail t@o
!:se i=1
!i i
!q
ec g2
_EOT
	cke0 xq-2 0 ./txq-2 '822937100 22'
	[ -f ./txq.mbox ]; ck_exx xq-2-mbox
	ck xq-2-dead - ./txq-2-dead '452609201 61'

	#{{{ `exit'/`quit' honoured via ~:call
	<< '__EOT' $cat > ./txitquit.in
define fun {
	ec fun>; eval $cmd $*; ec fun<
}
define ocm {
	ec ocm>; eval $call fun 5; ec ocm<
}
ec g1
mail t@o
!:call ocm
b
!.
ec g2
__EOT
	#}}}
	< ./txitquit.in $MAILX $ARGS -Smta=test://txitquit.mbox -Sescape=! -Scmd=exit -Scall=call > ./txitquit-1 2>$E0
	cke0 xitquit-1 5 ./txitquit-1 '320480849 13'
	[ -f ./txitquit.mbox ]; ck_exx xitquit-1-mbox
	< ./txitquit.in $MAILX $ARGS -Smta=test://txitquit.mbox -Sescape=! -Scmd=exit -Scall=xcall > ./txitquit-2 2>$E0
	cke0 xitquit-2 5 ./txitquit-2 '320480849 13'
	[ -f ./txitquit.mbox ]; ck_exx xitquit-2-mbox
	< ./txitquit.in $MAILX $ARGS -Smta=test://txitquit.mbox -Sescape=! -Scmd=quit -Scall=call > ./txitquit-3 2>$E0
	cke0 xitquit-3 5 ./txitquit-3 '320480849 13'
	[ -f ./txitquit.mbox ]; ck_exx xitquit-3-mbox
	< ./txitquit.in $MAILX $ARGS -Smta=test://txitquit.mbox -Sescape=! -Scmd=quit -Scall=xcall > ./txitquit-4 2>$E0
	cke0 xitquit-4 5 ./txitquit-4 '320480849 13'
	[ -f ./txitquit.mbox ]; ck_exx xitquit-4-mbox

	< ./txitquit.in $MAILX $ARGS -Smta=test://txitquit.mbox -Sescape=! -Scmd=: -Scall=call > ./txitquit-5 2>$E0
	cke0 xitquit-5 0 ./txitquit-5 '1559643201 26'
	ck xitquit-5-mbox - ./txitquit.mbox '823956539 99'

	#{{{ ~[FfMmQUu] without open folder
	<< '__EOT' $MAILX $ARGS -Smta=test://tfwdnobox -Sescape=! -st a@b >./tfwdnobox 2>$EX
po.
!F1
!f2
!M3
!m4
!Q5
!U6
!u7
.oh
!.
__EOT
	#}}}
	ck fwdnobox 0 ./tfwdnobox '3430165980 116' '2683711764 371'

	t_epilog "$@"
} #}}}

t_compose_edits() { #{{{ XXX very rudimentary
	# after: t_cmd_escapes
	t_prolog "${@}"

	#{{{ Something to use as "editor"
	${cat} <<-_EOT > ./ted.sh
	#!${SHELL}
	${cat} <<-__EOT > \${1}
	Fcc: t.out1
	To:
	Fcc: t.out2
	Subject: Fcc test 1
	Fcc: t.out3

	A body
	__EOT
	exit 0
	_EOT
	${chmod} 0755 ted.sh
	#}}}

	printf 'mail ./t1\n~s This subject is\nThis body is\n~.' | ${MAILX} ${ARGS} -Seditheaders >${E0} 2>$1
	cke0 1 0 ./t1 '3993703854 127'

	: > ./t6
	printf 'mail ./t6-x\n~s This subject is\nThis body is\n~e\n~.' |
		${MAILX} ${ARGS} -Seditheaders -SEDITOR=./ted.sh >${E0} 2>&1
	cke0 3 0 ./t.out1 '285981670 116'
	ck 4 - ./t.out2 '285981670 116'
	ck 5 - ./t.out3 '285981670 116'
	[ -f ./t6-x ]; ck_exx 6
	${rm} ./t.out1 ./t.out2 ./t.out3

	#{{{ Note t_compose_hooks adds ~^ stress tests
	<< '__EOT' ${MAILX} ${ARGS} -Sescape=! >./t11 2>${E0}
mail ./t8
!s This subject is
This body is
!^header
!^heade list
!^head list fcc
!^hea show fcc
!^he remove to
!^h insert fcc				 ./t8
!^h in fcc		 t9-x
!^h i fcc	 ./t10-x
!^h list
!^h show fcc
!^h remove-at fcc 2
!^h remove-a fcc 2
!^h sh fcc
!^h rem fcc
!^h s fcc
!^h i fcc ./t8
!^h sh fcc
!^h list
!.
__EOT
	#}}}
	ck 8 0 ./t8 '3993703854 127'
	[ -f ./t9-x ]; ck_exx 9
	[ -f ./t10-x ]; ck_exx 10
	cke0 11 - ./t11 '781253576 338'

	<<-_EOT ${MAILX} ${ARGS} -t >${E0} 2>&1
	Fcc: t12
	Subject: Fcc via -t test

	My body
	_EOT
	cke0 12 0 ./t12 '1289478830 122'

	#{{{ This test assumes code of `^' and `digmsg' is shared: see t_digmsg()
	echo 'b 1' > ./t14' x 1'
	echo 'b 2' > ./t14' x 2'
	<< '__EOT' ${MAILX} ${ARGS} -Sescape=! >./t14 2>${E0}
mail ./t15
!^h i	  subject		subject		  
!:se i="./t14 x 1"
!^h
!:ec =0
!^attachment list
!:ec =1
!^a insert "$i"
!:ec =2
!^a
!:ec =3
!^a list
!:ec =4
!^a i './t14 x 2'
!:ec =5
!^a
!:echo =6
!^a remove "$i"
!:ec =7
!^a
!:ec =8
!^a i $'\$i'
!:ec =10
!^a
!:ec =11
!^h
!:ec =12
!^a a  $i
!:echo =13
!^a attribute-set  "$i"		 filenames "  cannot wait	for you "
!:ec =14
!^a a  $i
!:ec =15
!^a attribute-s  "$i"		 filename "  cannot wait  for you "
!:ec =16
!^a a  $i
!:ec =17
!^a attribute-a 2
!:ec =18
!^a attribute-set-at 2	"filename"	 "private  eyes"
!:ec =19
!^a attribute-at 2
!:ec =20
!^a attribute-set-a 2 content-description "private c-desc"
!:ec =21
!^a attribute- 2
!:ec =22
!^a attribute-set- 2 content-ID "priv invd c-id"
!:ec =23
!^a attribute-at 2
!:ec =24
!^a attribute-set-at 2 content-TyPE tExT/mARkLO
!:ec =25
!^a attribute-at 2
!:ec =26
!^a attribute-set-at 2 content-TyPE ""
!:ec =27
!^a attribute-at 2
!:ec =28
!.
__EOT
	#}}}
	cke0 14 0 ./t14 '3756641871 1600'
	ck 15 - ./t15 '3890424254 641'

	t_epilog "${@}"
} #}}}

t_digmsg() { #{{{ XXX rudimentary; <> compose_edits()?
	t_prolog "${@}"

	#{{{
	<< '__EOT' ${MAILX} ${ARGS} -Scat="${cat}" -Ssed="${sed}" -Smta=test://t1 -Sescape=! >./t2 2>${EX}
mail ./t1
!s This subject is
This body is
!:ec --zero
!:digmsg - header list
!:ec "?<$^?> #<$^#> 0<$^0> 1<$^1> 2<$^2> *<$^*>"
!:ec --one
!:digmsg create - -
!:dig - header list
!:dig - h show subject
!:dig - H S to
!:dig - h remove to
!:dig - H
!:dig - h s to
!:dig rem -
!:ec --two
!:dig CREA -
!:dig - h;   readall x;	echon "<$x>";
!:dig - h s subject;readall x;echon "<$x>";;
!:dig R -
!:ec --three
!:		# nothing here as is comment
!^h i fcc	 ./t3
!:ec --four
!:dig c - -
!:dig - h
!:dig - h s fcc
!:ec --five
!^h r fcc
!:ec --six
!:dig - h
!:dig - h s fcc
!:dig - H I fcc ./t3
!:ec --seven
!:dig r -
!:ec --eight
!:dig - h
!:ec "?<$^?> #<$^#> 0<$^0> 1<$^1> 2<$^2> *<$^*>"
!:ec bye
!.
ec --hello again
File ./t3
ec --one
dig c 1 -
dig 1 h
dig 1 h s subject
ec --two
! > ./t4
File ./t4
ec --three
dig 1 h; ec "$?/$^ERRNAME"
dig c -; ec "$?/$^ERRNAME"
ec ==========
eval ! "$cat" ./t3 > ./t5
eval ! "$sed" \"s/This subject is/There subject was/\" < ./t3 >> ./t5
File ./t5
mail nowhere@exam.ple
!:ec ===1
!:dig c -; ec "$?/$^ERRNAME"; dig c 1; ec "$?/$^ERRNAME"; dig c 2; ec "$?/$^ERRNAME"
!:ec ===2.1
!:dig - h l;ec "$?/$^ERRNAME";readall d;ec "$?/$^ERRNAME <$d>"
!:ec =2.2
!:dig 1 h l;ec "$?/$^ERRNAME";readall d;ec "$?/$^ERRNAME <$d>"
!:ec =2.3
!^ h l
!:ec =2.4
!:dig 2 h l;ec "$?/$^ERRNAME";readall d;ec "$?/$^ERRNAME <$d>"
!:ec ===3.1
!:dig - h s to;ec "$?/$^ERRNAME";readall d;ec "$?/$^ERRNAME <$d>"
!:ec =3.2
!:dig 1 h s subject;ec "$?/$^ERRNAME";readall d;ec "$?/$^ERRNAME <$d>"
!:ec =3.3
!^ h s to
!:ec =3.4
!:dig 2 h s subject;ec "$?/$^ERRNAME";readall d;ec "$?/$^ERRNAME <$d>"
!:ec ==4.1
!:dig r -; ec "$?/$^ERRNAME"; dig r 1; ec "$?/$^ERRNAME"; dig r 2; ec "$?/$^ERRNAME"
!x
ec ======= new game new fun!
mail one@to.invalid
!s hossa
!:se expandaddr=-name
!:ec -one
!^ h i to two@to.invalid
!:ec "$?/$^ERRNAME"
!:ec --two
!^ h i cc no-name-allowed
!:ec "$?/$^ERRNAME"
!^ h i cc one@cc.invalid
!:ec "$?/$^ERRNAME"
!:ec --three
!:alias abcc one@bcc.invalid
!^ h i bcc abcc
!:ec "$?/$^ERRNAME"
!:se expandaddr=+addr
!^ h i bcc abcc
!:ec "$!/$?/$^ERRNAME"
!.
ec ======= in-mem
mail one@to.invalid
!s hossa
!:se expandaddr=-name
!:ec -one
!^^ h i to two@to.invalid
!:ec "^#=$^# ^0<$^0> ^1<$^1> ^2<$^2> $?/$^ERRNAME"
!:ec --two
!^^ h i cc no-name-allowed
!:ec "^#=$^# ^0<$^0> ^1<$^1> ^2<$^2> $?/$^ERRNAME"
!^^ h i cc one@cc.invalid
!:ec "^#=$^# ^0<$^0> ^1<$^1> ^2<$^2> $?/$^ERRNAME"
!:ec --three
!:alias abcc one@bcc.invalid
!^^ h i bcc abcc
!:ec "^#=$^# ^0<$^0> ^1<$^1> ^2<$^2> $?/$^ERRNAME"
!:se expandaddr=+addr
!^^ h i bcc abcc
!:ec "^#=$^# ^0<$^0> ^1<$^1> ^2<$^2> $?/$^ERRNAME"
!.
ec --bye
__EOT
	#}}}
	ck 1 0 ./t1 '2857830423 358'
	ck 2 - ./t2 '2066473197 1538' '742351069 482'
	ck 3 - ./t3 '3993703854 127'
	ck0 4 - ./t4
	ck 5 - ./t5 '2157992522 256'

	# [1091b026c9c8bcd26ce95aa90e7327757f9c0f32] check
	# While here ensure IDNA decoding does not happen
	# t6-7 used for t9,t12, too
	#{{{
	${cat} >> ./t6-7.eml <<'_EOT'
Date: Tue, 20 Apr 2021 00:23:10 +0200
To: Hey <bose@xn--kndelbrste-fcb0f>
Subject: =?utf-8?Q?=C3=BCbject?=
MIME-Version: 1.0
Content-Type: text/plain; charset=us-ascii
_EOT

	<< '__EOT' ${MAILX} ${ARGS} -Rf eml://./t6-7.eml >./t6 2>${E0}
define a_read_header_mline_res {
	local se name fullname
	read name fullname
	local se read=$? es=$! en=$^ERRNAME
	ec "read<$read> es=<$es> en<$en> name<$name> fullname<$fullname>"
	if $read -gt 0
		xcall a_read_header_mline_res
	elif $read -eq 0
		# That not! read name
	el
		echoe err
		xit
	en
}
dig c 1
dig 1 h show to
read es
ec "!=$! ?=$? es<$es>"
call a_read_header_mline_res
dig r 1
commandalias XY echo hui
read xy
XY
ec "back !<$!> ?<$?> xy<$xy>"
#
dig c 1 ^
dig 1 h show to
ec "#=$^# 0<$^0> 1<$^1> 2<$^2> 3<$^3> *<$^*> !=$! ?=$?"
#
dig 1 h show date
ec "#=$^# 0<$^0> 1<$^1> 2<$^2> 3<$^3> *<$^*> !=$! ?=$?"
dig r 1
__EOT
	#}}}
	cke0 6 0 ./t6 '1742318017 443'

	#
	<< '__EOT' ${MAILX} ${ARGS} -Rf eml://./t6-7.eml >./t7 2>${E0}
dig c 1; dig 1 e; read es; ec "!=$! ?=$? es<$es>"; dig r 1
dig c 1 ^; dig 1 e; ec "!=$! ?=$? ^#<$^#> ^0<$^0> ^1<$^1>"; dig r 1
__EOT
	cke0 7 0 ./t7 '1152956067 65'

	</dev/null ${MAILX} ${ARGS} -Y '#
dig c 1; dig 1 e; read es; ec "!=$! ?=$? es<$es>"; dig r 1
dig c 1 ^; dig 1 e; ec "!=$! ?=$? ^#<$^#> ^0<$^0> ^1<$^1>"; dig r 1
xit
		' -Rf eml://- >./t8 2>${E0}
	cke0 8 0 ./t8 '3776893695 101'

	#{{{
	</dev/null ${MAILX} ${ARGS} -Y '#
commandalias x \ec \"--- \$?/\$^ERRNAME,\"
ec ==1
dig c 1 -;x 1; dig 1 h; x 2
headerpick create t;x 3
headerpick t ignore date subject to;x 4
dig 1 h headerpick t; dig 1 h; dig r 1; x 5
ec ==2
dig c 1 -;x 10; dig 1 h; x 11
unheaderpick t ignore *;x 12
headerpick t retain date subject to; x 13
dig 1 h headerp t; dig 1 h; dig r 1; x 14
headerpick remove t;x 15
#
commandalias x \ec \"--- \$^#/\$^0/<\$^1> \$?/\$^ERRNAME,\"
ec ==20
dig c 1 ^;x 21; dig 1 h;x 22
headerpick create t;x 23
headerpick t ignore date subject to;x 24
dig 1 h headerpick t; dig 1 h; dig r 1;x 25
ec ==30
dig c 1 ^;x 31; dig 1 h;x 32
unheaderpick t ignore *;x 33
headerpick t retain date subject to;x 34
dig 1 h headerp t; dig 1 h; dig r 1;x 35
xit
		' -f t6-7.eml >./t9 2>${E0}
	#}}}
	cke0 9 0 ./t9 '3066466566 884'

	<< '__EOT' ${MAILX} ${ARGS} -Smta=test://t10 -Sescape=! >./t11 2>${E0}
ec in
mail l@d
!s This subject is
This body is
!:digmsg - header insert h1 $'b\n1\t\a2\n'
!:ec "^#=$^# ^0<$^0> ^1<$^1> $?/$^ERRNAME"
!^^ h i h2 $'b\n31\t\a4\n'
!:ec "^#=$^# ^0<$^0> ^1<$^1> $?/$^ERRNAME"
!^ h i h2 $'b\n5\t\a6\n'
!:ec 501
!^^ h i h2 $'b\n7\t8\n'
!:ec "^#=$^# ^0<$^0> ^1<$^1> ^2<$^2> $?/$^ERRNAME"
!.
ec ou
__EOT
	cke0 10 0 ./t10 '118680374 145'
	ck 11 - ./t11 '2967121016 122'

	#{{{
	</dev/null ${MAILX} ${ARGS} -Y '#
commandalias x \ec \"--- \$^#/\$^0/<\$^1><\$^2><\$^*> \$?/\$^ERRNAME,\"
dig c 1 ^;x 1
dig 1 h sho date;x 2
dig 1 h ins date no;x 3
dig 1 h ins date "Sat, 05 Jul 2025 00:01:53 +0200";x 4
dig 1 h sho date;x 5
se i="Sun, 06 Jul 2025 01:18:40 +0200"
dig 1 h ins date $i;x 6
dig 1 h sho date;x 7
dig 1 h rem date;x 8
dig 1 h rem date;x 9
dig 1 h sho date;x 10
dig 1 h ins date $i;x 11
dig 1 h sho date;x 12
dig 1 h remove-at date 1;x 13
dig 1 h remove-at date 1;x 14
dig 1 h sho date;x 15
xit
		' -f t6-7.eml >./t12 2>${E0}
	#}}}
	cke0 12 0 ./t12 '3845508032 788'

	t_epilog "${@}"
} #}}}

t_on_main_loop_tick() { #{{{
	t_prolog "${@}"

	t__scope_monster > ./tscope.in

	<./tscope.in ${MAILX} ${ARGS} -SNTICK='se on-main-loop-tick=v' >./tnscope 2>${E0}
	cke0 nscope 0 ./tnscope '2085181420 3810'

	<./tscope.in ${MAILX} ${ARGS} -SSCOPE=local -SNTICK='se on-main-loop-tick=v' >./tlocal 2>${E0}
	cke0 local 0 ./tlocal '2921881988 3973'

	<./tscope.in ${MAILX} ${ARGS} -SSCOPE=our -SNTICK='se on-main-loop-tick=v' >./tour 2>${E0}
	cke0 our 0 ./tour '2569220389 4117'

	t_epilog "${@}"
} #}}}

t_on_program_exit() { #{{{
	t_prolog "${@}"

	${MAILX} ${ARGS} -Son-program-exit=x -X 'define x {' -X 'ec jay' -X '}' -X x > ./t1 2>${E0}
	cke0 1 0 ./t1 '2820891503 4'

	${MAILX} ${ARGS} -Son-program-exit=x -X 'define x {' -X 'ec jay' -X '}' -X q > ./t2 2>${E0}
	cke0 2 0 ./t2 '2820891503 4'

	</dev/null ${MAILX} -Son-program-exit=x ${ARGS} -X 'define x {' -X 'ec jay' -X '}' > ./t3 2>${E0}
	cke0 3 0 ./t3 '2820891503 4'

	</dev/null ${MAILX} ${ARGS} -X 'define x {' -X 'ec jay' -X '}' -Son-program-exit=x \
		 -Smta=test://t5 -s subject -. hey@you > ./t4 2>${E0}
	cke0 4 0 ./t4 '2820891503 4'
	ck 5 - ./t5 '561900352 118'

	echo xit 3 | ${MAILX} ${ARGS} -Son-program-exit=x \
		-X 'define x {' -X 'ec a' -X mlist -X 'xit 4' -X 'ec b' -X '}' \
		> ./t6 2>${E0}
	cke0 6 3 ./t6 '4276659861 31'

	</dev/null ${MAILX} ${ARGS} -Son-program-exit=x \
		-X 'define x {' -X 'ec a' -X 'xit 4' -X 'ec b' -X '}' \
		 -Smta=test://t8 -s subject -. hey@you > ./t7 2>${E0}
	cke0 7 0 ./t7 '2418082923 2'
	ck 8 - ./t8 '561900352 118'

	gm sub s1 to 1 from 1 body b1 > ./t.mbox

	${MAILX} ${ARGS} -Son-program-exit=x -Rf \
		-X 'define x {' -X 'ec a' -X h -X 'xit 4' -X 'ec b' -X '}' \
		-Y x3 -Y 'ec c' \
		t.mbox > ./t9 2>${EX}
	ck 9 3 ./t9 '2418082923 2' '2121229457 60'

	</dev/null ${MAILX} ${ARGS} -Son-program-exit=x -Sescape=! \
		-X 'define x {' -X 'ec a' -X headers -X 'xit 4' -X 'ec b' -X '}' \
		-Y '!:x5' -Y 'echo c' \
		-Smta=test://t11 -s subject -. hey@you > ./t10 2>${EX}
	ck 10 5 ./t10 '2418082923 2' '2121229457 60'
	[ -f ./t11 ]; ck_exx 11

	${MAILX} ${ARGS} -Son-program-exit=x -Sescape=! \
		-X 'define x {' -X 'echo a' -X h -X 'xit 4' -X 'ec b' -X '}' \
		-Y \
'mail h@y
!:x7
!.
ec c
' \
		-Smta=test://t13 > ./t12 2>${EX}
	ck 12 7 ./t12 '2418082923 2' '2121229457 60'
	[ -f ./t13 ]; ck_exx 13

	t_epilog "${@}"
} #}}}
#}}}

# Heavy use of/rely on state machine (behavior) and basics {{{
t_compose_hooks() { #{{{ TODO monster (v15-compat: splice stuff falls off)
	t_prolog "${@}"

	if have_feat cmd-csop; then :; else
		t_echoskip '[!CMD_CSOP]'
		t_epilog "${@}"
		return
	fi

	#{{{
	printf '\n--\nmysig\n' > ./tsig.in
	<< '__EOT' ${MAILX} ${ARGS} -Smta=test://tsig -Sescape=! > ./tsig.out 2>${E0}
define h1 {
	!< ./tsig.in
}
define h2 {
	!r ./tsig.in
}
define h3 {
	!:se indentprefix='_/\_'
	!R ./tsig.in
}
define h4 {
  Ciao!
  !:se sign=$'\n--Silver'
  !a
  !:call .h4
}
define .h4 {
  digmsg - h l
  ec "1:$^0: $^*"
  digmsg c -
  digmsg - h l
  local readall x
  ec "2:$x"
  digmsg r -
  digmsg - h l
  ec "3:$^0: $^*"
}
define hd1 { # TODO no here document expansion yet +hhd[234]
  Ciao!
	!r - _EOT
$sign
_EOT
ech 1
	!:ec 1
}
define hd2 {
  Ciao!
	!r - -_EOT
				$sign
				_EOT
				ech 2
	!:ec 2
}
define hd3 {
  Ciao!
	!r - '_EOT'
$sign
_EOT
ech 3
	!:ec 3
}
define hd4 {
  Ciao!
	!r - '-_EOT'
		$sign
		_EOT
		ech 4
	!:ec 4
}
se on-compose-embed=h1
m t1@o
!ss1
b1
!.
ec "$!/$?/$^ERRNAME"
se on-compose-embed=h2
m t2@o
!ss2
b2
!.
ec "$!/$?/$^ERRNAME"
se on-compose-embed=h3
m t3@o
!ss3
b3
!.
ec "$!/$?/$^ERRNAME"
se on-compose-embed=h4
m t4@o
!ss4
b4
!.
ec "$!/$?/$^ERRNAME"
se on-compose-embed=hd1
m h1@o
!sh1
!.
ec "$!/$?/$^ERRNAME"
se on-compose-embed=hd2
m h2@o
!sh2
!.
ec "$!/$?/$^ERRNAME"
se on-compose-embed=hd3
m h3@o
!sh3
!.
ec "$!/$?/$^ERRNAME"
se on-compose-embed=hd4
m h4@o
!sh4
!.
ec "$!/$?/$^ERRNAME"
__EOT
	#}}}
	cke0 sig 0 ./tsig '1696504352 1030'
	ck sig-out - ./tsig.out '1548089240 288'

	#{{{
	<< '__EOT' ${MAILX} ${ARGS} -Smta=test://teasy -Sescape=! > ./teasy.out 2>${E0}
define oce {
	se oce=$((oce + 1))
	ec "in oce=$oce"
}
define ocm {
	!:se ocm=$((ocm + 1))
	!:ec "in embed=$ocm"
	embed>
	!i oce
	!i ocm
	!p
	!i ocl
	embed<
}
define ocl {
	se ocl=$((ocl + 1))
	ec "in ocl=$ocl"
	se from=u$ocl@i
}
define occ {
	se occ=$((occ + 1))
	ec "in occ=$occ"
	se from=c$occ@i
}
se on-compose-enter=oce on-compose-embed=ocm on-compose-leave=ocl on-compose-cleanup=occ from=i@u
var oce ocm ocl occ
m
!tt@o
!ssub
!.
var oce ocm ocl occ
local m t@o
!ssub
!.
var oce ocm ocl occ
__EOT
	#}}}
	cke0 easy 0 ./teasy '2727359398 304'
	ck easy-out - ./teasy.out '2448673264 368'

	#{{{
	<< '__EOT' ${MAILX} ${ARGS} -Smta=test://tsyn1.mbox -Sescape=! > ./tsyn1 2>${E0}
define oce {
	ec in oce
}
define fun {
	ec fun: no escapes!
}
define ocm {
	!:ec in embed
	embed>
	!:call fun
	!p
	!x
	ec ERR
	xit
}
define ocl {
	ec in ocl
}
define occ {
	ec in occ
}
se on-compose-enter=oce on-compose-embed=ocm on-compose-leave=ocl on-compose-cleanup=occ
#
ec g1
mail t@o
!ssub
!.
ec g2
__EOT
	#}}}
	cke0 syn1 0 ./tsyn1 '1917408233 94'
	[ -f ./tsyn1.mbox ]; ck_exx syn1-mbox

	#{{{
	<< '__EOT' ${cat} > ./txitquit.in
define fun {
	ec fun: no escapes!
	eval "$cmd" "$*"
}
define ocm {
	!:ec in embed
	embed>
	!:eval "$call" fun 5
	!p
}
define ocl {
	ec in ocl
}
define occ {
	ec in occ
}
se on-compose-embed=ocm on-compose-leave=ocl on-compose-cleanup=occ
#
ec g1
mail t@o
!ssub
!.
ec g2
__EOT
	#}}}
	< ./txitquit.in ${MAILX} ${ARGS} -Smta=test://txitquit.mbox -Sescape=! -Scmd=xit -Scall=call > ./txitquit-1 2>${E0}
	cke0 xitquit-1 5 ./txitquit-1 '3432455750 29'
	[ -f ./txitquit.mbox ]; ck_exx xitquit-1-mbox
	< ./txitquit.in ${MAILX} ${ARGS} -Smta=test://txitquit.mbox -Sescape=! -Scmd=xit -Scall=xcall > ./txitquit-2 2>${E0}
	cke0 xitquit-2 5 ./txitquit-2 '3432455750 29'
	[ -f ./txitquit.mbox ]; ck_exx xitquit-2-mbox
	< ./txitquit.in ${MAILX} ${ARGS} -Smta=test://txitquit.mbox -Sescape=! -Scmd=quit -Scall=call > ./txitquit-3 2>${E0}
	cke0 xitquit-3 5 ./txitquit-3 '3432455750 29'
	[ -f ./txitquit.mbox ]; ck_exx xitquit-3-mbox
	< ./txitquit.in ${MAILX} ${ARGS} -Smta=test://txitquit.mbox -Sescape=! -Scmd=quit -Scall=xcall > ./txitquit-4 2>${E0}
	cke0 xitquit-4 5 ./txitquit-4 '3432455750 29'
	[ -f ./txitquit.mbox ]; ck_exx xitquit-4-mbox

	< ./txitquit.in ${MAILX} ${ARGS} -Smta=test://txitquit.mbox -Sescape=! -Scmd=: -Scall=call > ./txitquit-5 2>${E0}
	cke0 xitquit-5 0 ./txitquit-5 '1177374138 101'
	ck xitquit-5-mbox - ./txitquit.mbox '3205730227 117'

	{ echo line one&&echo line two&&echo line three; } > ./t.readctl
	{ echo echo four&&echo echo five&&echo echo six; } > ./t.attach

	#{{{ Supposed to extend t_compose_edits with ~^ stress tests!
	${cat} <<'__EOT' > ./t.rc
commandali d \\digmsg
commandali x 'ec "$^0=$^#=$^@"; \call x "$^0"'
se on-compose-enter=t_oce on-compose-embed=t_ocm on-compose-leave=t_ocl on-compose-cleanup=t_occ  fullnames
define bail {
	echoerr "Failed: $1.  Bailing out"
	xit
}
define x {
	if $1 -ne $2; xcall bail "$3: $1!=$2"; el; ec "$3": ok; en
}
define ia {
	local se xh=$1 mls=$2 mult=$3
	if -z $mls; se mls=211; en
	if -z $mult; se mult=1; en

	d - h; x 210 "ia $xh 1-0"
	d - h i "$xh" diet <"$xh"@exam.ple> spliced; x 210 "ia $xh 1-1"
	if $mult -ne 0
		d - h i "$xh" "<${xh}2@exam.ple>"; x 210 "ia $xh 1-2"
		d - h i "$xh" "${xh}3@exam.ple"; x 210 "ia $xh 1-3"
	el
		d - h i "$xh" "<${xh}2@exam.ple>"; x 506 "ia $xh 1-2.2"
	en
	d - h l "$xh"; x 210 "ia $xh 1-4"
	d - h s "$xh"; x "$mls" "ia $xh 1-5"

	if -z "$t_remove"; return; en

	d - h r "$xh"; x 210 "ia $xh 2-1"
	d - h r "$xh"; x 501 "ia $xh 2-2"
	d - h l "$xh"; x 501 "ia $xh 2-3"
	d - h s "$xh"; x 501 "ia $xh 2-4"

	#
	d - h i "$xh" "diet <x$xh@exam.ple> spliced"; x 210 "ia $xh 3-1"
	if $mult -ne 0
		d - h i "$xh" "<x${xh}2@exam.ple>"; x 210 "ia $xh 3-2"
		d - h i "$xh" "x${xh}3@exam.ple"; x 210 "ia $xh 3-3"
	en
	d - h l "$xh"; x 210 "ia $xh 3-4"
	d - h s "$xh"; x "$mls" "ia $xh 3-5"

	d - h remove-at "$xh" 1; x 210 "ia $xh 3-6"
	if $mult -ne 0
		d - h remove-a "$xh" 1; x 210 "ia $xh 3-7"
		d - h remove- "$xh" 1; x 210 "ia $xh 3-8"
	en
	d - h remove- "$xh" 1; x 501 "ia $xh 3-9"
	d - h remove- "$xh" T; x 505 "ia $xh 3-10"
	d - h l "$xh"; x 501 "ia $xh 3-11"
	d - h s "$xh"; x 501 "ia $xh 3-12"

	#
	d - h i "$xh" "diet <$xh@exam.ple>"; x 210 "ia $xh 4-1"
	if $mult -ne 0
		d - h i "$xh" "<${xh}2@exam.ple> (comment) \\\"Quot(e)d\\\""; x 210 "ia $xh 4-2"
		d - h i "$xh" "${xh}"3@exam.ple; x 210 "ia $xh 4-3"
	en
	d - h l "$xh"; x 210 "hea list $xh 4-4"
	d - h s "$xh"; x "$mls" "ia $xh 4-5"

	if $mult -ne 0
		d - h remove- "$xh" 3; x 210 "ia $xh 4-6"
		d - h s "$xh"; x "$mls" "ia $xh 4-7"
		d - h remove- "$xh" 2; x 210 "ia $xh 4-8"
	en
	d - h s "$xh"; x $mls "ia $xh 4-9"
	d - h remove- "$xh" 1; x 210 "ia $xh 4-10"
	d - h remove- "$xh" 1; x 501 "ia $xh 4-11"
	d - h remove- "$xh" T; x 505 "ia $xh 4-12"
	d - h l "$xh"; x 501 "ia $xh 4-13"
	d - h s "$xh"; x 501 "ia $xh 4-14"
}
define ir {
	local se xh=$1 mult=$2 mls=$3
	if -z $mls; se mls=211; en

	d - h; x 210 "ir ($xh) 0-1"

	d - h i "$xh" <"$xh"@exam.ple>; x 210 "ir $xh 1-1"
	if $mult -ne 0
		d - h i "$xh" "<${xh}2@exam.ple>"; x 210 "ir $xh 1-2"
		d - h i "$xh" "${xh}3@exam.ple"; x 210 "ir $xh 1-3"
	el
		d - h i "$xh" "<${xh}2@exam.ple>"; x 506 "ir $xh 1-4"
	en
	d - h l "$xh"; x 210 "ir $xh 1-5"
	d - h s "$xh"; x $mls "ir $xh 1-6"

	if -z $t_remove; return; en

	d - h r "$xh"; x 210 "ir $xh 2-1"
	d - h r "$xh"; x 501 "ir $xh 2-2"
	d - h l "$xh"; x 501 "$es ir $xh 2-3"
	d - h s "$xh"; x 501 "ir $xh 2-4"

	#
	d - h i "$xh" "<$xh@exam.ple>"; x 210 "ir $xh 3-1"
	if $mult -ne 0
		d - h i "$xh" "<${xh}2@exam.ple>"; x 210 "ir $xh 3-2"
		d - h i "$xh" "${xh}3@exam.ple"; x 210 "ir $xh 3-3"
	en
	d - h l "$xh"; x 210 "ir $xh 3-4"
	d - h s "$xh"; x $mls "ir $xh 3-5"

	d - h remove- "$xh" 1; x 210 "ir $xh 3-6"
	if $mult -ne 0 && $xh != subject
		d - h remove- "$xh" 1; x 210 "ir $xh 3-7"
		d - h remove- "$xh" 1; x 210 "ir $xh 3-8"
	en
	d - h remove- "$xh" 1; x 501 "ir $xh 3-9"
	d - h remove- "$xh" T; x 505 "ir $xh 3-10"
	d - h s "$xh"; x 501 "ir $xh 3-11"

	#
	d - h i "$xh" " <$xh@exam.ple> "; x 210 "ir $xh 4-1"
	if $mult -ne 0
		d - h i "$xh" "<${xh}2@exam.ple> "; x 210 "ir $xh 4-2"
		d - h i "$xh" "${xh}3@exam.ple"; x 210 "ir $xh 4-3"
	en
	d - h l "$xh"; x 210 "ir $xh 4-4"
	d - h s "$xh"; x $mls "ir $xh 4-5"

	if $mult -ne 0 && $xh != subject
		d - h remove- "$xh" 3; x 210 "ir $xh 4-6"
		d - h s "$xh"; x "$mls" "ir $xh 4-7"
		d - h remove- "$xh" 2; x 210 "ir $xh 4-8"
		d - h s "$xh"; x "$mls" "ir $xh 4-9"
	en
	d - h remove- "$xh" 1; x 210 "ir $xh 4-10"
	d - h remove- "$xh" 1; x 501 "ir $xh 4-11"
	d - h remove- "$xh" T; x 505 "ir $xh 4-12"
	d - h s "$xh"; x 501 "ir $xh 4-13"
}
define t_hea {
	ec t_hea ENTER
	# In collect.c order
	call ia from
	call ia sender '' 0
	call ia To
	call ia cC
	call ia bCc
	call ia reply-To
	call ia mail-Followup-to
	call ir messAge-id 0
	call ir rEfErEncEs 1
	call ir in-Reply-to 1
	call ir subject 1 212 # Not a "ref", but works (with tweaks); XXX Date: only in t_digmsg!
	call ia freeForm1 212
	call ia freeform2 212

	d - h s MAILX-Command; x 212 "t_hea 1000"
	d - h s MAILX-raw-TO; x 211 "t_hea 1001"

	ec t_hea LEAVE
}
define t_attach {
	ec t_attach ENTER

	d - a; x 501 "a 0-1"
	d - a a ./t.readctl; x 501 "attach 0-2"
	d - a attribute- 1; x 501 "attach 0-3"

	d - a i ./t.readctl=ascii; x 210 "attach 1-1"
	d - a l; x 212 "attach 1-2"
	d - a a ./t.readctl; x 212 "attach 1-3"
	d - a a t.readctl; x 212 "attach 1-4"
	d - a attribute- 1; x 212 "attach 1-5"

	d - a attribute-set ./t.readctl filename rctl; x 210 "attach 1-6"
	d - a attribute-s t.readctl content-description Au; x 210 "attach 1-7"
	d - a attribute-set- 1 content-id <10.du@ich>; x 210 "attach 1-8"

	d - a a ./t.readctl; x 212 "attach 1-9"
	d - a a t.readctl; x 212 "attach 1-10"
	d - a a rctl; x 212 "attach 1-11"
	d - a attribute- 1; x 212 "attach 1-12"

	#
	d - a i ./t.attach=latin1; x 210 "attach 2-1"
	d - a; x 212 "attach 2-2"
	d - a a ./t.attach; x 212 "attach 2-3"
	d - a a t.attach; x 212 "attach 2-4"
	d - a attribute- 2; x 212 "attach 2-5"

	d - a attribute-s ./t.attach filename tat; x 210 "attach 2-6"
	d - a attribute-s t.attach content-description Au2; x 210 "attach 2-7"
	d - a attribute-set- 2 content-id <20.du@wir>; x 210 "attach 2-8"
	d - a attribute-set- 2 content-type application/x-sh; x 210 "attach 2-9"

	d - a a ./t.attach; x 212 "attach 2-10"
	d - a a t.attach; x 212 "attach 2-11"
	d - a a tat; x 212 "attach 2-12"
	d - a attribute- 2; x 212 "attach 2-13"

	#
	if -z "$t_remove"; return; en

	d - a remove ./t.readctl; x 210 "attach 3-1"
	d - a r ./t.attach; x 210 "attach 3-2"
	d - a	  r		 ./t.readctl; x 501 "attach 3-3"
	d - a	  r		 ./t.attach; x 501 "attach 3-4"
	d - a l; x 501 "attach 3-5"

	#
	d - a i ./t.attach=latin1; x 210 "attach 4-1"
	d - a i ./t.attach=latin1; x 210 "attach 4-2"
	d - a; x 212 "attach 4-3"
	d - a	  r		 t.attach; x 506 "attach 4-4 $es"
	d - a remove- T; x 505 "attach 4-5"
	d - a r ./t.attach; x 210 "attach 4-6"
	d - a r ./t.attach; x 210 "attach 4-7"
	d - a	  r		 ./t.attach; x 501 "aattach 4-8 $es"
	d - a; x 501 "attach 4-9"

	#
	d - a i ./t.attach=latin1; x 210 "attach 5-1"
	d - a i ./t.attach=latin1; x 210 "attach 5-2"
	d - a i ./t.attach=latin1; x 210 "attach 5-3"
	d - a; x 212 "attach 5-4"

	d - a remove- 3; x 210 "attach 5-5"
	d - a remove- 3; x 501 "attach 5-6"
	d - a remove- 2; x 210 "attach 5-7"
	d - a remove- 2; x 501 "attach 5-8"
	d - a remove- 1; x 210 "attach 5-9"
	d - a remove- 1; x 501 "attach 5-10"

	d - a; x 501 "attach 5-11"

	#
	d - a i ./t.attach=latin1; x 210 "attach 6-1"
	d - a i ./t.attach=latin1; x 210 "attach 6-2"
	d - a i ./t.attach=latin1; x 210 "attach 6-3"
	d - a; x 212 "attach 6-4"

	d - a remove- 1; x 210 "attach 6-5"
	d - a remove- 1; x 210 "attach 6-6"
	d - a remove- 1; x 210 "attach 6-7"
	d - a remove- 1; x 501 "attach 6-8"

	d - a; x 501 "attach 6-9"

	ec t_attach LEAVE
}
define t_oce {
	ec on-compose-enter
	alt alter1@exam.ple alter2@exam.ple
	alt
	set autocc='alter1@exam.ple autocc'
	alias autocc alter2@exam.ple
	digmsg create - -;ec "$?/$!/$^ERRNAME";\
		dig - h;\
		dig - h s mailX-command;\
		dig - H S sUbject;\
		dig - h s tO;\
		dig - h s Cc;\
		dig - h s bCc;\
		dig - h s Mailx-raw-to;\
		dig - h s mailX-raw-cc;\
		dig - h s maiLx-raw-bcc;\
		dig - h s maIlx-orig-sender;\
		dig - h s mAilx-orig-from;\
		dig - h s mailx-orig-tO;\
		dig - h s mailx-orig-Cc;\
		dig - h s mailx-oriG-bcc;\
		dig r -;ec "$?/$!/$^ERRNAME"
	dig c -;ec "$?/$!/$^ERRNAME";\
		dig - h;readall x;echon "$x";\
		dig r -;ec "$?/$!/$^ERRNAME"
}
define t_ocm {
	oce>
	!:ec on-compose-embed
	!:call t_hea
	!:call t_attach
	oce=
	!^^h
	!:ec "$^0: $^*"
	!^^a
	!:ec "$^0: $^*"
	!p
	oce<
}
define t_ocl {
	ec on-compose-leave
	#>al alt
	#eval alt "$al" alter3@exam.ple alter4@exam.ple
	alt alter3@exam.ple alter4@exam.ple
	se autobcc=autobcc
	alias autobcc alter3@exam.ple alter4@exam.ple # always metoo in Bcc:!
	alt
	digmsg c - -;ec "$?/$!/$^ERRNAME";\
		dig - h;\
		dig - h s mailX-command;\
		dig - h s sUbject;\
		dig - h s tO;\
		dig - h s Cc;\
		dig - h s bCc;\
		dig - h s Mailx-raw-to;\
		dig - h s mailX-raw-cc;\
		dig - h s maiLx-raw-bcc;\
		dig - h s maIlx-orig-sender;\
		dig - h s mAilx-orig-from;\
		dig - h s mailx-orig-tO;\
		dig - h s mailx-orig-Cc;\
		dig - h s mailx-oriG-bcc;\
		dig r -;ec "$?/$!/$^ERRNAME"
	dig c -;ec "$?/$!/$^ERRNAME";\
		dig - h;readall x;echon "$x";\
		dig r -;ec "$?/$!/$^ERRNAME"
}
define t_occ {
	ec on-compose-cleanup
	unalt *
	alt
	# XXX error message variable digmsg create - -;ec "$?/$!/$^ERRNAME";\
		digmsg - hea;\
		dig - h show mailX-command;\
		dig - h s sUbject;\
		dig - h s tO;\
		dig - h s Cc;\
		dig - h S bCc;\
		dig - h s Mailx-raw-to;\
		dig - h s mailX-raw-cc;\
		dig - h s maiLx-raw-bcc;\
		dig - h s maIlx-orig-sender;\
		dig - h s mAilx-orig-from;\
		dig - h s mailx-orig-tO;\
		dig - h s mailx-orig-Cc;\
		dig - H S mailx-oriG-bcc;\
		dig r -;ec "$?/$!/$^ERRNAME"
	# ditto dig c -;ec "$?/$!/$^ERRNAME";\
		dig - h;readall x;echon "$x";\
		dig r -;ec "$?/$!/$^ERRNAME"
}
__EOT
	#}}}

	printf 'm this-goes@nowhere\nbody\n!.\n' |
		${MAILX} ${ARGS} -Sescape=! -Sstealthmua=noagent -X'source ./t.rc' -Smta=test://tm1 > ./tm1.out 2>${E0}
	cke0 m1 0 ./tm1 '2543921427 2095'
	ck m1-out - ./tm1.out '220711117 10282'

	printf 'm this-goes@nowhere\nbody\n!.\n' |
		MAILRC=./t.rc ${MAILX} ${ARGS} -:u -Sescape=! -Sstealthmua=noagent -Smta=test://tm2 \
			-St_remove=1 > ./tm2.out 2>${E0}
	cke0 m2 0 ./tm2 '161605867 167'
	ck m2-out - ./tm2.out '1621139887 25700'

	## OLD v15-compat

	#{{{ Supposed to extend t_compose_edits with ~^ stress tests!
	${cat} <<'__EOT__' > ./t.rc
define bail {
	echoerr "Failed: $1.  Bailing out"; ec "~x"; xit
}
define xerr {
	>es csop substr "$1" 0 1
	if $es -ne 2; xcall bail "$2: $1"; en
}
define read_mline_res {
	readsh hl; se len=$? es=$! en=$^ERRNAME; ec "$len/$es/$^ERRNAME: $hl"
	if $es -ne $^ERR-NONE; xcall bail read_mline_res
	eli $len -ne 0; \xcall read_mline_res
	en
}
define ins_addr {
	se xh=$1
	ec "~^hea list"; read hl; ec "$hl"; call xerr "$hl" "in_addr ($xh) 0-1"

	ec "~^h insert $xh 'diet <$xh@exam.ple> spliced'"; read es; ec "$es"; call xerr "$es" "ins_addr $xh 1-1"
	ec "~^h i $xh <${xh}2@exam.ple>"; read es; ec "$es"; call xerr "$es" "ins_addr $xh 1-2"
	ec "~^h i $xh ${xh}3@exam.ple"; read es; ec "$es"; call xerr "$es" "ins_addr $xh 1-3"
	ec "~^h list $xh"; read hl; ec "$hl"; call xerr "$hl" "ins_addr $xh 1-4"
	ec "~^h show $xh"; read es; call xerr "$es" "ins_addr $xh 1-5"
	call read_mline_res

	if -z $t_remove; return; en

	ec "~^h remove $xh"; read es; call xerr "$es" "ins_addr $xh 2-1"
	ec "~^h r $xh"; read es; >es csop substr "$es" 0 3
	if $es != 501; xcall bail "ins_addr $xh 2-2"; en
	ec "~^h l $xh"; read es; >es csop substr "$es" 0 3
	if $es != 501; xcall bail "ins_addr $xh 2-3"; en
	ec "~^h s $xh"; read es; >es csop substr "$es" 0 3
	if $es != 501; xcall bail "ins_addr $xh 2-4"; en

	#
	ec "~^h i $xh 'diet <$xh@exam.ple> spliced'"; read es; ec "$es"; call xerr "$es" "ins_addr $xh 3-1"
	ec "~^h i $xh <${xh}2@exam.ple>"; read es; ec "$es"; call xerr "$es" "ins_addr $xh 3-2"
	ec "~^h i $xh ${xh}3@exam.ple"; read es; ec "$es"; call xerr "$es" "ins_addr $xh 3-3"
	ec "~^h l $xh"; read hl; ec "$hl"; call xerr "$hl" "ins_addr $xh 3-4"
	ec "~^h s $xh"; read es; call xerr "$es" "ins_addr $xh 3-5"
	call read_mline_res

	ec "~^h remove-at $xh 1"; read es; call xerr "$es" "ins_addr $xh 3-6"
	ec "~^h remove-a $xh 1"; read es; call xerr "$es" "ins_addr $xh 3-7"
	ec "~^h remove- $xh 1"; read es; call xerr "$es" "ins_addr $xh 3-8"
	ec "~^h remove- $xh 1"; read es; >es csop substr "$es" 0 3
	if $es != 501; xcall bail "ins_addr $xh 3-9"; en
	ec "~^h remove- $xh T"; read es; >es csop substr "$es" 0 3
	if $es != 505; xcall bail "ins_addr $xh 3-10"; en
	ec "~^h l $xh"; read es; >es csop substr "$es" 0 3
	if $es != 501; xcall bail "ins_addr $xh 3-11"; en
	ec "~^h s $xh"; read es; >es csop substr "$es" 0 3
	if $es != 501; xcall bail "ins_addr $xh 3-12"; en

	#
	ec "~^h i $xh 'diet <$xh@exam.ple> spliced'"; read es; ec "$es"; call xerr "$es" "ins_addr $xh 4-1"
	ec "~^h i $xh <${xh}2@exam.ple>\ (comment)\ \\\"Quot(e)d\\\"";
		read es; ec "$es"; call xerr "$es" "ins_addr $xh 4-2"
	ec "~^h i $xh ${xh}3@exam.ple"; read es; ec "$es"; call xerr "$es" "ins_addr $xh 4-3"
	ec "~^h l $xh"; read hl; ec "$hl"; call xerr "$hl" "hea list $xh 3-4"
	ec "~^h s $xh"; read es; call xerr "$es" "ins_addr $xh 4-5"
	call read_mline_res

	ec "~^h remove- $xh 3"; read es; call xerr "$es" "ins_addr $xh 4-6"
	ec "~^h remove- $xh 2"; read es; call xerr "$es" "ins_addr $xh 4-7"
	ec "~^h remove- $xh 1"; read es; call xerr "$es" "ins_addr $xh 4-8"
	ec "~^h remove- $xh 1"; read es; >es csop substr "$es" 0 3
	if $es != 501; xcall bail "ins_addr $xh 4-9"; en
	ec "~^h remove- $xh T"; read es; >es csop substr "$es" 0 3
	if $es != 505; xcall bail "ins_addr $xh 4-10"; en
	ec "~^h l $xh"; read es; >es csop substr "$es" 0 3
	if $es != 501; xcall bail "ins_addr $xh 4-11"; en
	ec "~^h s $xh"; read es; >es csop substr "$es" 0 3
	if $es != 501; xcall bail "ins_addr $xh 4-12"; en
}
define ins_ref {
	se xh=$1 mult=$2
	ec "~^h"; read hl; ec "$hl"; call xerr "$hl" "ins_ref ($xh) 0-1"

	ec "~^h i $xh <$xh@exam.ple>"; read es; ec "$es"; call xerr "$es" "ins_ref $xh 1-1"
	if $mult -ne 0
		ec "~^h i $xh <${xh}2@exam.ple>"; read es; ec "$es"; call xerr "$es" "ins_ref $xh 1-2"
		ec "~^h i $xh ${xh}3@exam.ple"; read es; ec "$es"; call xerr "$es" "ins_ref $xh 1-3"
	el
		ec "~^h i $xh <${xh}2@exam.ple>"; read es; >es csop substr "$es" 0 3
		if $es != 506; xcall bail "ins_ref $xh 1-4"; en
	en

	ec "~^h l $xh"; read hl; ec "$hl"; call xerr "$hl" "ins_ref $xh 1-5"
	ec "~^h s $xh"; read es; call xerr "$es" "ins_ref $xh 1-6"
	call read_mline_res

	if -z $t_remove; return; en

	ec "~^h r $xh"; read es; call xerr "$es" "ins_ref $xh 2-1"
	ec "~^h r $xh"; read es; >es csop substr "$es" 0 3
	if $es != 501; xcall bail "ins_ref $xh 2-2"; en
	ec "~^h l $xh"; read es; >es csop substr "$es" 0 3
	if $es != 501; xcall bail "$es ins_ref $xh 2-3"; en
	ec "~^h s $xh"; read es; >es csop substr "$es" 0 3
	if $es != 501; xcall bail "ins_ref $xh 2-4"; en

	#
	ec "~^h i $xh <$xh@exam.ple>"; read es; ec "$es"; call xerr "$es" "ins_ref $xh 3-1"
	if $mult -ne 0
		ec "~^h i $xh <${xh}2@exam.ple>"; read es; ec "$es"; call xerr "$es" "ins_ref $xh 3-2"
		ec "~^h i $xh ${xh}3@exam.ple"; read es; ec "$es"; call xerr "$es" "ins_ref $xh 3-3"
	en
	ec "~^h l $xh"; read hl; ec "$hl"; call xerr "$hl" "ins_ref $xh 3-4"
	ec "~^h s $xh"; read es; call xerr "$es" "ins_ref $xh 3-5"
	call read_mline_res

	ec "~^h remove- $xh 1"; read es; call xerr "$es" "ins_ref $xh 3-6"
	if $mult -ne 0 && $xh != subject
		ec "~^h remove- $xh 1"; read es; call xerr "$es" "ins_ref $xh 3-7"
		ec "~^h remove- $xh 1"; read es; call xerr "$es" "ins_ref $xh 3-8"
	en
	ec "~^h remove- $xh 1"; read es; >es csop substr "$es" 0 3
	if $es != 501;;; xcall bail "ins_ref $xh 3-9"; en
	ec "~^hea remove- $xh T"; read es; >es csop substr "$es" 0 3
	if $es != 505; xcall bail "ins_ref $xh 3-10"; en
	ec "~^h s $xh"; read es; >es csop substr "$es" 0 3
	if $es != 501; xcall bail "ins_ref $xh 3-11"; en

	#
	ec "~^h i $xh <$xh@exam.ple> "; read es; ec "$es"; call xerr "$es" "ins_ref $xh 4-1"
	if $mult -ne 0
		ec "~^h i $xh <${xh}2@exam.ple> "; read es; ec "$es"; call xerr "$es" "ins_ref $xh 4-2"
		ec "~^h i $xh ${xh}3@exam.ple"; read es; ec "$es"; call xerr "$es" "ins_ref $xh 4-3"
	en
	ec "~^h l $xh"; read hl; ec "$hl"; call xerr "$hl" "ins_ref $xh 4-4"
	ec "~^h s $xh"; read es; call xerr "$es" "ins_ref $xh 4-5"
	call read_mline_res

	if $mult -ne 0 && $xh != subject
		ec "~^h remove- $xh 3"; read es; call xerr "$es" "ins_ref $xh 4-6"
		ec "~^h remove- $xh 2"; read es; call xerr "$es" "ins_ref $xh 4-7"
	en
	ec "~^h remove- $xh 1"; read es; call xerr "$es" "ins_ref $xh 4-8"
	ec "~^h remove- $xh 1"; read es; >es csop substr "$es" 0 3
	if $es != 501; xcall bail "ins_ref $xh 4-9"; en
	ec "~^h remove- $xh T"; read es; >es csop substr "$es" 0 3
	if $es != 505; xcall bail "ins_ref $xh 4-10"; end
	ec "~^h s $xh"; read es; >es csop substr "$es" 0 3
	if $es != 501; xcall bail "ins_ref $xh 4-11"; en
}
define t_hea {
	ec t_hea ENTER
	# In collect.c order
	call ins_addr from
	call ins_ref sender 0 # Not a "ref", but works
	call ins_addr To
	call ins_addr cC
	call ins_addr bCc
	call ins_addr reply-To
	call ins_addr mail-Followup-to
	call ins_ref messAge-id 0
	call ins_ref rEfErEncEs 1
	call ins_ref in-Reply-to 1
	call ins_ref subject 1 # Not a "ref", but works (with tweaks)
	call ins_addr freeForm1
	call ins_addr freeform2

	ec "~^h s MAILX-Command"; read es; call xerr "$es" "t_hea 1000"
	call read_mline_res
	ec "~^h s MAILX-raw-TO"; read es; call xerr "$es" "t_hea 1001"
	call read_mline_res

	ec t_hea LEAVE
}
define t_attach {
	ec t_attach ENTER

	ec "~^attachment"; read hl; ec "$hl"; >es csop substr "$hl" 0 3
	if $es != 501; xcall bail "attach 0-1"; en

	ec "~^att a ./t.readctl"; read hl; ec "$hl"; >es csop substr "$hl" 0 3
	if $es != 501; xcall bail "attach 0-2"; en
	ec "~^a attribute- 1"; read hl; ec "$hl"; >es csop substr "$hl" 0 3
	if $es != 501; xcall bail "attach 0-3"; en

	ec "~^a i ./t.readctl=ascii"; read hl; ec "$hl"; call xerr "$hl" "attach 1-1"
	ec "~^a l"; read es; ec "$es";call xerr "$es" "attach 1-2"
	call read_mline_res
	ec "~^a a ./t.readctl"; read es; ec "$es";call xerr "$es" "attach 1-3"
	call read_mline_res
	ec "~^a a t.readctl"; read es; ec "$es";call xerr "$es" "attach 1-4"
	call read_mline_res
	ec "~^a attribute- 1"; read es; ec "$es";call xerr "$es" "attach 1-5"
	call read_mline_res

	ec "~^a attribute-set ./t.readctl filename rctl"; read es; ec "$es";call xerr "$es" "attach 1-6"
	ec "~^a attribute-s t.readctl content-description Au"; read es; ec "$es";call xerr "$es" "attach 1-7"
	ec "~^a attribute-set- 1 content-id <10.du@ich>"; read es; ec "$es";call xerr "$es" "attach 1-8"

	ec "~^a a ./t.readctl"; read es; ec "$es";call xerr "$es" "attach 1-9"
	call read_mline_res
	ec "~^a a t.readctl"; read es; ec "$es";call xerr "$es" "attach 1-10"
	call read_mline_res
	ec "~^a a rctl"; read es; ec "$es";call xerr "$es" "attach 1-11"
	call read_mline_res
	ec "~^a attribute- 1"; read es; ec "$es";call xerr "$es" "attach 1-12"
	call read_mline_res

	#
	ec "~^a i ./t.attach=latin1"; read hl; ec "$hl"; call xerr "$hl" "attach 2-1"
	ec "~^a"; read es; ec "$es";call xerr "$es" "attach 2-2"
	call read_mline_res
	ec "~^a a ./t.attach"; read es; ec "$es";call xerr "$es" "attach 2-3"
	call read_mline_res
	ec "~^a a t.attach"; read es; ec "$es";call xerr "$es" "attach 2-4"
	call read_mline_res
	ec "~^a attribute- 2"; read es; ec "$es";call xerr "$es" "attach 2-5"
	call read_mline_res

	ec "~^a attribute-s ./t.attach filename tat"; read es; ec "$es";call xerr "$es" "attach 2-6"
	ec "~^a attribute-s t.attach content-description Au2"; read es; ec "$es";call xerr "$es" "attach 2-7"
	ec "~^a attribute-set- 2 content-id <20.du@wir>"; read es; ec "$es";call xerr "$es" "attach 2-8"
	ec "~^a attribute-set- 2 content-type application/x-sh"; read es; ec "$es";call xerr "$es" "attach 2-9"

	ec "~^a a ./t.attach"; read es; ec "$es";call xerr "$es" "attach 2-10"
	call read_mline_res
	ec "~^a a t.attach"; read es; ec "$es";call xerr "$es" "attach 2-11"
	call read_mline_res
	ec "~^a a tat"; read es; ec "$es";call xerr "$es" "attach 2-12"
	call read_mline_res
	ec "~^a attribute- 2"; read es; ec "$es";call xerr "$es" "attach 2-13"
	call read_mline_res

	#
	if -z $t_remove; return; en

	ec "~^a remove ./t.readctl"; read es; call xerr "$es" "attach 3-1"
	ec "~^a r ./t.attach"; read es; call xerr "$es" "attach 3-2"
	ec "~^   a	  r		 ./t.readctl"; read es;>es csop substr "$es" 0 3
	if $es != 501
		xcall bail "attach 3-3"
	en
	ec "~^   a	  r		 ./t.attach"; read es;>es csop  substr "$es" 0 3
	if $es != 501; xcall bail "attach 3-4"; en
	ec "~^a l"; read es; >es csop substr "$es" 0 3
	if $es != 501; xcall bail "attach 3-5"; en

	#
	ec "~^a i ./t.attach=latin1"; read hl; ec "$hl"; call xerr "$hl" "attach 4-1"
	ec "~^a i ./t.attach=latin1"; read hl; ec "$hl"; call xerr "$hl" "attach 4-2"
	ec "~^a"; read es; ec "$es";call xerr "$es" "attach 4-3"
	call read_mline_res
	ec "~^   a	  r		 t.attach"; read es;>es csop substr "$es" 0 3
	if $es != 506; xcall bail "attach 4-4 $es"; en
	ec "~^a remove- T"; read es; >es csop substr "$es" 0 3
	if $es != 505; xcall bail "attach 4-5"; en
	ec "~^a r ./t.attach"; read es; call xerr "$es" "attach 4-6"
	ec "~^a r ./t.attach"; read es; call xerr "$es" "attach 4-7"
	ec "~^   a	  r		 ./t.attach"; read es;>es csop substr "$es" 0 3
	if $es != 501; xcall bail "attach 4-8 $es"; end
	ec "~^a"; read es; >es csop substr "$es" 0 3
	if $es != 501; xcall bail "attach 4-9"; en

	#
	ec "~^a i ./t.attach=latin1"; read hl; ec "$hl"; call xerr "$hl" "attach 5-1"
	ec "~^a i ./t.attach=latin1"; read hl; ec "$hl"; call xerr "$hl" "attach 5-2"
	ec "~^a i ./t.attach=latin1"; read hl; ec "$hl"; call xerr "$hl" "attach 5-3"
	ec "~^a"; read es; ec "$es";call xerr "$es" "attach 5-4"
	call read_mline_res

	ec "~^a remove- 3"; read es; call xerr "$es" "attach 5-5"
	ec "~^a remove- 3"; read es; >es csop substr "$es" 0 3
	if $es != 501; xcall bail "attach 5-6"; en
	ec "~^a remove- 2"; read es; call xerr "$es" "attach 5-7"
	ec "~^a remove- 2"; read es; >es csop substr "$es" 0 3
	if $es != 501; xcall bail "attach 5-8"
	en
	ec "~^a remove- 1"; read es; call xerr "$es" "attach 5-9"
	ec "~^a remove- 1"; read es; >es csop substr "$es" 0 3
	if $es != 501; xcall bail "attach 5-10"; en

	ec "~^a"; read es; >es csop substr "$es" 0 3
	if $es != 501; xcall bail "attach 5-11"; en

	#
	ec "~^a i ./t.attach=latin1"; read hl; ec "$hl"; call xerr "$hl" "attach 6-1"
	ec "~^a i ./t.attach=latin1"; read hl; ec "$hl"; call xerr "$hl" "attach 6-2"
	ec "~^a i ./t.attach=latin1"; read hl; ec "$hl"; call xerr "$hl" "attach 6-3"
	ec "~^a"; read es; ec "$es";call xerr "$es" "attach 6-4"
	call read_mline_res

	ec "~^a remove- 1"; read es; call xerr "$es" "attach 6-5"
	ec "~^a remove- 1"; read es; call xerr "$es" "attach 6-6"
	ec "~^a remove- 1"; read es; call xerr "$es" "attach 6-7"
	ec "~^a remove- 1"; read es; >es csop substr "$es" 0 3
	if $es != 501; xcall bail "attach 6-8"; en

	ec "~^a"; read es; >es csop substr "$es" 0 3
	if $es != 501; xcall bail "attach 6-9"; en

	ec t_attach LEAVE
}
define t_ocs {
	read ver
	ec t_ocs
	call t_hea
	call t_attach
}
define t_oce {
	ec on-compose-enter
	alternates alter1@exam.ple alter2@exam.ple
	alternates
	set autocc='alter1@exam.ple autocc'
	alias autocc alter2@exam.ple
	digmsg create - -;ec "$?/$!/$^ERRNAME";\
		digmsg - hea list;\
		digmsg - hea show mailX-command;\
		digmsg - hea show sUbject;\
		digmsg - hea show tO;\
		digmsg - hea show Cc;\
		digmsg - hea show bCc;\
		digmsg - hea show Mailx-raw-to;\
		digmsg - hea show mailX-raw-cc;\
		digmsg - hea show maiLx-raw-bcc;\
		digmsg - hea show maIlx-orig-sender;\
		digmsg - hea show mAilx-orig-from;\
		digmsg - hea show mailx-orig-tO;\
		digmsg - hea show mailx-orig-Cc;\
		digmsg - hea show mailx-oriG-bcc;\
		digmsg - hea show maIlx-editeD-SENDER;\
		digmsg - hea show maIlx-editeD-origiN;\
		digmsg remove -;ec "$?/$!/$^ERRNAME"
	digmsg create -;ec "$?/$!/$^ERRNAME";\
		digmsg - hea list;readall x;echon "$x";\
		digmsg remove -;ec "$?/$!/$^ERRNAME"
}
define t_ocl {
	ec on-compose-leave
	#>al alternates
	#eval alternates $al alter3@exam.ple alter4@exam.ple
	alternates alter3@exam.ple alter4@exam.ple
	set autobcc=autobcc
	alias autobcc alter3@exam.ple alter4@exam.ple # always metoo in Bcc:!
	alternates
	digmsg create - -;ec "$?/$!/$^ERRNAME";\
		digmsg - hea list;\
		digmsg - hea show mailX-command;\
		digmsg - hea show sUbject;\
		digmsg - hea show tO;\
		digmsg - hea show Cc;\
		digmsg - hea show bCc;\
		digmsg - hea show Mailx-raw-to;\
		digmsg - hea show mailX-raw-cc;\
		digmsg - hea show maiLx-raw-bcc;\
		digmsg - hea show maIlx-orig-sender;\
		digmsg - hea show mAilx-orig-from;\
		digmsg - hea show mailx-orig-tO;\
		digmsg - hea show mailx-orig-Cc;\
		digmsg - hea show mailx-oriG-bcc;\
		digmsg - hea show maIlx-editeD-SENDER;\
		digmsg - hea show maIlx-editeD-origiN;\
		digmsg remove -;ec "$?/$!/$^ERRNAME"
	digmsg create -;ec "$?/$!/$^ERRNAME";\
		digmsg - hea list;readall x;echon "$x";\
		digmsg remove -;ec "$?/$!/$^ERRNAME"
}
define t_occ {
	ec on-compose-cleanup
	unalternates *
	alternates
	# XXX error message variable digmsg create - -;ec "$?/$!/$^ERRNAME";\
		digmsg - hea list;\
		digmsg - hea show mailX-command;\
		digmsg - hea show sUbject;\
		digmsg - hea show tO;\
		digmsg - hea show Cc;\
		digmsg - hea show bCc;\
		digmsg - hea show Mailx-raw-to;\
		digmsg - hea show mailX-raw-cc;\
		digmsg - hea show maiLx-raw-bcc;\
		digmsg - hea show maIlx-orig-sender;\
		digmsg - hea show mAilx-orig-from;\
		digmsg - hea show mailx-orig-tO;\
		digmsg - hea show mailx-orig-Cc;\
		digmsg - hea show mailx-oriG-bcc;\
		digmsg - hea show maIlx-editeD-SENDER;\
		digmsg - hea show maIlx-editeD-origiN;\
		digmsg remove -;ec "$?/$!/$^ERRNAME"
	# ditto digmsg create -;ec "$?/$!/$^ERRNAME";\
		digmsg - hea list;readall x;echon "$x";\
		digmsg remove -;ec "$?/$!/$^ERRNAME"
}
set on-compose-splice=t_ocs \
	on-compose-enter=t_oce on-compose-leave=t_ocl \
		on-compose-cleanup=t_occ
__EOT__
	#}}}

	printf 'se fullnames;m this-goes@nowhere\nbody\n!.\n' |
		${MAILX} ${ARGS} -Sescape=! -Sstealthmua=noagent -X'source ./t.rc' -Smta=test://t1 > ./t1-x 2>${E0}
	ck_ex0 1-estat
	${cat} ./t1-x >> ./t1
	cke0 1 - ./t1 '3586279020 10382'

	printf 'm this-goes@nowhere\nbody\n!.\n' |
	${MAILX} ${ARGS} -Sescape=! -Sstealthmua=noagent -St_remove=1 -X'source ./t.rc' -Smta=test://t2 > ./t2-x 2>${E0}
	ck_ex0 2-estat
	${cat} ./t2-x >> ./t2
	cke0 2 - ./t2 '1033439970 12630'

	##

	# Some state machine stress, shell compose hook, localopts for hook, etc.
	# readctl in child. ~r as HERE document
	#{{{
	printf 'local mail ex@am.ple\nbody\n!.\n     varshow t_oce t_ocs t_ocs_sh t_ocl t_occ autocc' |
		${MAILX} ${ARGS} -Sescape=! \
		-Smta=test://t3 \
		-X'
define bail {
	echoerr "Failed: $1.  Bailing out"; echo "~x"; xit
}
define xerr {
	>es csop substr "$1" 0 1
	if $es != 2; xcall bail "$2"; en
}
define read_mline_res {
	read hl; se len=$? es=$! en=$^ERRNAME; ec "$len/$es/$^ERRNAME: $hl"
	if $es -ne $^ERR-NONE; xcall bail read_mline_res
	eli $len -ne 0; \xcall read_mline_res
	end
}
define _work {
	if $# -eq 1; local se i=$1; else; local pp : $((i = $2, ++i)); end
	if $i -lt 111
		: $((j = i % 10))
		if $j -ne 0
			se j=xcall
		else
			echon "$i.. "
			se j=call
		end
		\eval "$j" _work "$1" "$i"
		return "$?"
	end
	: $((i += $1))
	return "$i"
}
define _read {
	se line; read line; se es=$? en=$^ERRNAME ; ec "read:$es/$en: $line"
	if ${es} -ne -1; xcall _read; end
	readctl remove "$cwd"/t.readctl; ec "readctl remove:$?/$^ERRNAME"
}
define t_ocs {
	read ver
	ec t_ocs
	ec "~^header list"; read hl; echo "$hl"; >es csop substr "$hl" 0 1
	if $es != 2; xcall bail "header list"; end
	#
	call _work 1; ec "$?"
  echo "~^header insert cc splicy\ diet\ <splice@exam.ple>\ spliced";\
		read es; ec "$es"; >es csop substr "$es" 0 1
	if $es != 2; xcall bail "be diet"; end
	ec "~^header insert cc <splice2@exam.ple>";\
		read es; echo "$es"; >es csop substr "$es" 0 1
	if $es != 2; xcall bail "be diet2"; end
	#
	call _work 2; ec "$?"
  echo "~^header insert bcc juicy\ juice\ <juice@exam.ple>\ spliced";\
		read es; echo "$es"; >es csop substr "$es" 0 1
	if $es != 2; xcall bail "be juicy"; end
	ec "~^header insert bcc juice2@exam.ple";\
		read es; ec "$es"; >es csop substr "$es" 0 1
	if $es != 2; xcall bail "be juicy2";end
	ec "~^header insert bcc juice3\ <juice3@exam.ple>";\
		read es; echo "$es";>es csop substr "$es" 0 1
	if $es != 2; xcall bail "be juicy3"; end
	ec "~^header insert bcc juice4@exam.ple";\
		read es; echo "$es";>es csop substr "$es" 0 1
	if $es != 2; xcall bail "be juicy4"; end
	#
	echo "~^header remove-at bcc 3"; read es; echo "$es"; >es csop substr "$es" 0 1
	if $es != 2; xcall bail "remove juicy5"; end
	ec "~^header remove-at bcc 2"; read es; echo "$es"; >es csop substr "$es" 0 1
	if $es != 2; xcall bail "remove juicy6"; end
	ec "~^header remove-at bcc 3"; read es; echo "$es"; >es csop substr "$es" 0 3
	if $es != 501; xcall bail "failed to remove-at"; end
	# Add duplicates which ought to be removed!
	ec "~^header insert bcc juice4@exam.ple"; read es; echo "$es"; >es csop substr "$es" 0 1
	if $es != 2; xcall bail "be juicy4-1"; end
	ec "~^header insert bcc juice4@exam.ple"; read es; echo "$es"; >es csop substr "$es" 0 1
	if $es != 2; xcall bail "be juicy4-2"; end
	ec "~^header insert bcc juice4@exam.ple"; read es; echo "$es"; >es csop substr "$es" 0 1
	if $es != 2; xcall bail "be juicy4-3"; end
	ec "~:set t_ocs"

	#
	call _work 3; ec "$?"
	ec "~r - '__EOT'"
	>i ! echo just knock if you can hear me;\
		i=0;\
		while [ $i -lt 24 ]; do printf "%s " $i; i=$(expr $i + 1); done;\
		echo relax
	echon "shell-cmd says $?/$^ERRNAME: $i"
	ec "~x  will not become interpreted, we are reading until __EOT"
	ec "__EOT"
	read r_status; ec "~~r status output: $r_status"
	ec "~:ec \"$? $! $^ERRNAME\""
	read r_status
	ec "~~r status from parent: $r_status"

	#
	call _work 4; ec "$?"
	>cwd cwd;ec "cwd:$?"
	readctl create "$cwd"/t.readctl ;ec "readctl:$?/$^ERRNAME"; call _read

	#
	call _work 5; ec "$?"
	ec "~^header show MAILX-Command"; read es;
		call xerr "$es" "t_hea 1000"; call read_mline_res
	ec "~^header show MAILX-raw-TO"; read es;\
		call xerr "$es" "t_hea 1001"; xcall read_mline_res

	echoerr IT IS WRONG IF YOU SEE THIS
}
define t_oce {
	ec on-compose-enter
	se t_oce autobcc=oce@exam.ple
	alternates alter1@exam.ple alter2@exam.ple
	alternates
	digmsg create - -;ec "$?/$!/$^ERRNAME";\
		digmsg - header list;\
		digmsg - header show mailX-command;\
		digmsg - header show sUbject;\
		digmsg - header show tO;\
		digmsg - header show Cc;\
		digmsg - header show bCc;\
		digmsg - header show Mailx-raw-to;\
		digmsg - header show mailX-raw-cc;\
		digmsg - header show maiLx-raw-bcc;\
		digmsg - header show maIlx-orig-sender;\
		digmsg - header show mAilx-orig-from;\
		digmsg - header show mailx-orig-tO;\
		digmsg - header show mailx-orig-Cc;\
		digmsg - header show mailx-oriG-bcc;\
		digmsg remove -;ec "$?/$!/$^ERRNAME"
}
define t_ocl {
	ec on-compose-leave
	se t_ocl autocc=ocl@exam.ple
	unalternates *
	alternates alter3@exam.ple alter4@exam.ple
	alternates
	digmsg create - -;ec "$?/$!/$^ERRNAME";\
		digmsg - header list;\
		digmsg - header show mailX-command;\
		digmsg - header show sUbject;\
		digmsg - header show tO;\
		digmsg - header show Cc;\
		digmsg - header show bCc;\
		digmsg - header show Mailx-raw-to;\
		digmsg - header show mailX-raw-cc;\
		digmsg - header show maiLx-raw-bcc;\
		digmsg - header show maIlx-orig-sender;\
		digmsg - header show mAilx-orig-from;\
		digmsg - header show mailx-orig-tO;\
		digmsg - header show mailx-orig-Cc;\
		digmsg - header show mailx-oriG-bcc;\
		digmsg remove -;ec "$?/$!/$^ERRNAME"
}
define t_occ {
	ec on-compose-cleanup
	se t_occ autocc=occ@exam.ple
	unalternates *
	alternates
	# XXX error message digmsg create - -;echo "$?/$!/$^ERRNAME";\
		digmsg - header list;\
		digmsg - header show mailX-command;\
		digmsg - header show sUbject;\
		digmsg - header show tO;\
		digmsg - header show Cc;\
		digmsg - header show bCc;\
		digmsg - header show Mailx-raw-to;\
		digmsg - header show mailX-raw-cc;\
		digmsg - header show maiLx-raw-bcc;\
		digmsg - header show maIlx-orig-sender;\
		digmsg - header show mAilx-orig-from;\
		digmsg - header show mailx-orig-tO;\
		digmsg - header show mailx-orig-Cc;\
		digmsg - header show mailx-oriG-bcc;\
		digmsg remove -;ec "$?/$!/$^ERRNAME"
}
se fullnames on-compose-splice=t_ocs \
	on-compose-splice-shell="read ver;echo t_ocs-shell;\
		echo \"~t shell@exam.ple\"; echo \"~:set t_ocs_sh\"" \
	on-compose-enter=t_oce on-compose-leave=t_ocl \
	on-compose-cleanup=t_occ
		' > ./t3-x 2>${E0}
	#}}}
	ck_ex0 3-estat
	${cat} ./t3-x >> ./t3
	cke0 3 - ./t3 '2390285044 2354'

	# Reply, forward, resend, Resend

	<< '__EOT' ${MAILX} ${ARGS} -Smta=test://t4 -Sescape=! > ./t4-x 2>${EX}
se from=f1@z
m t1@z
b1
!.
se stealthmua=noagent
var from
se fullnames
local m
!t t2@z
!:se from='du <f2@z>' fullnames
b2
!.
var from
__EOT
	ck_ex0 4-intro-estat

	#{{{
	${cat} << '__EOT' > ./t4.in
ec "start: $? $! $^ERRNAME"
File ./t4
ec "File: $? $! $^ERRNAME";ec;ec
reply 1
this is content of reply 1
!.
ec "reply 1: $? $! $^ERRNAME";ec;ec
Reply 1 2
this is content of Reply 1 2
!.
ec "Reply 1 2: $? $! $^ERRNAME";ec;ec
forward 1 fwdex@am.ple
this is content of forward 1
!.
ec "forward 1: $? $! $^ERRNAME";ec;ec
se forward-inject-head=$'-- forward (%a)(%d)(%f)(%i)(%n)(%r) --\n'
se forward-inject-tail=$'-- end of forward (%i) --\n'
forward 2 fwdex@am.ple
this is content of forward 2
!.
ec "forward 2: $? $! $^ERRNAME";ec;ec
se showname
forward 2 fwdex2@am.ple
this is content of forward 2, 2nd, with showname set
!.
ec "forward 2, 2nd: $? $! $^ERRNAME";ec;ec
resend 1 2 resendex@am.ple
ec "resend 1 2: $? $! $^ERRNAME";ec;ec
Resend 1 2 Resendex@am.ple
ec "Resend 1 2: $? $! $^ERRNAME";ec;ec
__EOT
	< ./t4.in ${MAILX} ${ARGS} -Sescape=! -Smta=test://t4 -X'
		define bail {
			echoerr "Failed: $1.  Bailing out"; ec "~x"; xit
		}
		define xerr {
			>es csop substr "$1" 0 1
			if $es != 2; xcall bail "$2"; end
		}
		define read_mline_res {
			readsh hl; se len=$? es=$! en=$^ERRNAME;ec "  mline_res:$len/$es/$^ERRNAME: $hl"
			if $es -ne $^ERR-NONE
				xcall bail read_mline_res
			elif $len -ne 0
				\xcall read_mline_res
			end
		}
		define work_hl {
			ec "~^header show $1"; read es;
				call xerr "$es" "work_hl $1"; ec "$1 ->"; call read_mline_res
			if $# -gt 1
				shift
				xcall work_hl "$@"
			end
		}
		define t_ocs {
			read ver
			ec t_ocs version "$ver"
			ec "~^header list"; readsh hl; ec "$hl";
			echoerr "the header list is $hl"; call xerr "$hl" "header list"
			eval vpospar set "$hl"
			shift
			xcall work_hl "$@"
			echoerr IMPLERR
		}
		define t_oce {
			ec on-XY-enter
			se t_oce autobcc=oce@exam.ple
			digmsg create - -;ec "$?/$!/$^ERRNAME";\
				digmsg - header list;\
				digmsg - header show mailX-command;\
				digmsg - header show sUbject;\
				digmsg - header show tO;\
				digmsg - header show Cc;\
				digmsg - header show bCc;\
				digmsg - header show Mailx-raw-to;\
				digmsg - header show mailX-raw-cc;\
				digmsg - header show maiLx-raw-bcc;\
				digmsg - header show maIlx-orig-sender;\
				digmsg - header show mAilx-orig-from;\
				digmsg - header show mailx-orig-tO;\
				digmsg - header show mailx-orig-Cc;\
				digmsg - header show mailx-oriG-bcc;\
				digmsg remove -;ec "$?/$!/$^ERRNAME"
		}
		define t_ocl {
			ec on-XY-leave
			se t_ocl autocc=ocl@exam.ple
			digmsg create - -;ec "$?/$!/$^ERRNAME";\
				digmsg - header list;\
				digmsg - header show mailX-command;\
				digmsg - header show sUbject;\
				digmsg - header show tO;\
				digmsg - header show Cc;\
				digmsg - header show bCc;\
				digmsg - header show Mailx-raw-to;\
				digmsg - header show mailX-raw-cc;\
				digmsg - header show maiLx-raw-bcc;\
				digmsg - header show maIlx-orig-sender;\
				digmsg - header show mAilx-orig-from;\
				digmsg - header show mailx-orig-tO;\
				digmsg - header show mailx-orig-Cc;\
				digmsg - header show mailx-oriG-bcc;\
				digmsg remove -;ec "$?/$!/$^ERRNAME"
		}
		define t_occ {
			ec on-XY-cleanup
			se t_occ autocc=occ@exam.ple
			# XXX error message digmsg create - -;echo "$?/$!/$^ERRNAME";\
				digmsg - header list;\
				digmsg - header show mailX-command;\
				digmsg - header show sUbject;\
				digmsg - header show tO;\
				digmsg - header show Cc;\
				digmsg - header show bCc;\
				digmsg - header show Mailx-raw-to;\
				digmsg - header show mailX-raw-cc;\
				digmsg - header show maiLx-raw-bcc;\
				digmsg - header show maIlx-orig-sender;\
				digmsg - header show mAilx-orig-from;\
				digmsg - header show mailx-orig-tO;\
				digmsg - header show mailx-orig-Cc;\
				digmsg - header show mailx-oriG-bcc;\
				digmsg remove -;ec "$?/$!/$^ERRNAME"
		}
		define t_oce_r { # XXX use normal callbacks
			ec on-resend-enter
			se t_oce autobcc=oce@exam.ple
		}
		se on-compose-splice=t_ocs \
			on-compose-enter=t_oce on-compose-leave=t_ocl \
				on-compose-cleanup=t_occ \
			on-resend-enter=t_oce_r on-resend-cleanup=t_occ
	' >> ./t4-x 2>>${EX}
	#}}}
	ck_ex0 4-estat
	${cat} ./t4-x >> ./t4
	ck 4 - ./t4 '2416299422 10055' '1312459649 605'

	t_epilog "${@}"
} #}}}

t_mass_recipients() { #{{{
	t_prolog "${@}"

	#{{{
	${cat} <<'__EOT' > ./t.rc
define bail {
	echoerr "Failed: $1.  Bailing out"; xit 1
}
define ins_addr {
	local se nr=$1
	dig - h i "$2$3" "$2$nr@$2"
	if $^? -ne 0; xcall bail "ins_addr $2$3 1-$nr"; en
	: $((nr += 1))
	if $nr -le $maximum; xcall ins_addr "$nr" "$2" "$3"; en
}
define bld_alter {
	local se nr=$1
	alt "$2$nr@$2"
	al "$2$((nr + 1))@$2" "$2$nr@$2"
	: $((nr += 2))
	if $nr -le $maximum; xcall bld_alter "$nr" "$2"; en
}
define t_oce {
!: call ins_addr 1 t o
!: call ins_addr 1 c c
!: call ins_addr 1 b cc
}
define t_ocl {
	if -n $t_remove
		call bld_alter 2 t
		call bld_alter 1 c
	en
}
se on-compose-embed=t_oce on-compose-leave=t_ocl
__EOT
	#}}}

	t1() {
		printf 'm this-goes@nowhere\nbody\n!.\n' |
			${MAILX} ${ARGS} -Sescape=! -Sstealthmua=noagent \
				-X'source ./t.rc' -Smta=test://t1.${1} -Smaximum=${2} \
				>./t1.${1}-x 2>${E0}
		E=${?}
		${cat} ./t1.${1}-x >> ./t1.${1}
		return ${E}
	}
	if [ -n "${KEEP_DATA}" ] || [ ${LOOPS_MAX} -eq ${LOOPS_BIG} ]; then
		t1 big ${LOOPS_BIG}
		cke0 1.big 0 ./t1.big '3835365533 51534'
	fi
	if [ -n "${KEEP_DATA}" ] || [ ${LOOPS_MAX} -eq ${LOOPS_SMALL} ]; then
		t1 small ${LOOPS_SMALL}
		cke0 1.small - ./t1.small '3647549277 4686'
	fi

	t2() {
		printf 'm this-goes@nowhere\nbody\n!.\n' |
		${MAILX} ${ARGS} -Sescape=! -Sstealthmua=noagent \
			-St_remove=y -X'source ./t.rc' -Smta=test://t2.${1} -Smaximum=${2} \
			>./t2.${1}-x 2>${E0}
		E=${?}
		${cat} ./t2.${1}-x >> ./t2.${1}
		return ${E}
	}
	if [ -n "${KEEP_DATA}" ] || [ ${LOOPS_MAX} -eq ${LOOPS_BIG} ]; then
		t2 big ${LOOPS_BIG}
		cke0 2.big 0 ./t2.big '3768249992 34402'
	fi
	if [ -n "${KEEP_DATA}" ] || [ ${LOOPS_MAX} -eq ${LOOPS_SMALL} ]; then
		t2 small ${LOOPS_SMALL}
		cke0 2.small - ./t2.small '4042568441 3170'
	fi

	t_epilog "${@}"
} #}}}

t_lreply_futh_rth_etc() { #{{{
	t_prolog "${@}"

	#{{{
	${cat} <<'_EOT' > ./t.mbox
From neverneverland  Sun Jul 23 13:46:25 2017
Subject: Bugstop: five miles out 1
Reply-To: mister originator2 <mr2@originator>, bugstop@five.miles.out
From: mister originator <mr@originator>
To: bugstop-commit@five.miles.out, laber@backe.eu
Cc: is@a.list
Mail-Followup-To: bugstop@five.miles.out, laber@backe.eu, is@a.list
In-reply-to: <20170719111113.bkcMz%laber@backe.eu>
Date: Wed, 19 Jul 2017 09:22:57 -0400
Message-Id: <20170719132257.766AF781267@originator>

 >  |Sorry, I think I misunderstand something. I would think that

That's appalling.

From neverneverland  Fri Jul  7 22:39:11 2017
Subject: Bugstop: five miles out 2
Reply-To: mister originator2<mr2@originator>,bugstop@five.miles.out,is@a.list
From: mister originator <mr@originator>
To: bugstop-commit@five.miles.out
Cc: is@a.list
Message-ID: <149945963975.28888.6950788126957753723.reportbug@five.miles.out>
Date: Fri, 07 Jul 2017 16:33:59 -0400

capable of changing back.

From neverneverland  Fri Jul  7 22:42:00 2017
Subject: Bugstop: five miles out 3
Reply-To: mister originator2 <mr2@originator>, bugstop@five.miles.out
From: mister originator <mr@originator>
To: bugstop-commit@five.miles.out
Cc: is@a.list
Message-ID: <149945963975.28888.6950788126957753746.reportbug@five.miles.out>
Date: Fri, 07 Jul 2017 16:33:59 -0400
List-Post: <mailto:bugstop@five.miles.out>

are you ready, boots?

From neverneverland  Sat Aug 19 23:15:00 2017
Subject: Bugstop: five miles out 4
Reply-To: mister originator2 <mr2@originator>, bugstop@five.miles.out
Content-Transfer-Encoding: 7bit
From: mister originator <mr@originator>
To: bugstop@five.miles.out
Cc: is@a.list
Message-ID: <149945963975.28888.6950788126qtewrqwer.reportbug@five.miles.out>
Date: Fri, 07 Jul 2017 16:33:59 -0400
List-Post: <mailto:bugstop@five.miles.out>

are you ready, boots?
_EOT
	#}}}

	#{{{
	<<'_EOT' ${MAILX} ${ARGS} -Sescape=! -Smta=test://t1 -Rf ./t.mbox >> ./t1 2>${EX}
define r {
	set m="This is text of \"reply ${1}."
	reply 1 2 3
!I m
1".
!.
!I m
2".
!.
!I m
3".
!.
	echo -----After reply $1.1 - $1.3: $?/$^ERRNAME
}
define R {
	set m="This is text of \"Reply ${1}."
	eval Reply $2
!I m
!I 2
".
!.
	echo -----After Reply $1.$2: $?/$^ERRNAME
}
define _Lh {
!I m
!I n
".
}
define _Ls {
	set m="This is text of \"Lreply ${1}." on-compose-embed=_Lh n=$2
	eval Lreply $2
}
define L {
	# We need two indirections for this test: one for the case that Lreply
	# fails because of missing recipients: we need to read EOF next, thus
	# place this in _Ls last; and second for the succeeding cases EOF is
	# not what these should read, so embed it over the backside!
	# (A shame we do not have redirection++ like a Bourne/K/POSIX shell!)
	call _Ls "$@"
	echo -----After Lreply $1.$2: $?/$^ERRNAME
}
define x {
	commandalias lc '\local call'
	lc r $1
	lc R $1 1; lc R $1 2; lc R $1 3; lc R $1 4
	lc L $1 1; lc L $1 2; lc L $1 3
	uncommandalias lc
}
define tweak {
	echo;echo '===== CHANGING === '"$*"' =====';echo
	eval "$@"
}
#
se from=laber@backe.eu
mlist is@a.list
call x 1
call tweak set reply-to-honour
call x 2
call tweak set followup-to
call x 3
call tweak set followup-to-honour
call x 4
call tweak mlist bugstop@five.miles.out
call x 5
call tweak mlsubscribe bugstop@five.miles.out
call x 6
call tweak set recipients-in-cc
call x 7
# While here, test that *fullnames* works (also here)
call tweak set fullnames
reply 1
This message should have *fullnames* in the header.
!.
# Revert
call tweak unmlsubscribe bugstop@five.miles.out';' \
	set followup-to-add-cc nofullnames
call x 8
call tweak mlsubscribe bugstop@five.miles.out
call x 9
_EOT
	#}}}
	ck 1 0 ./t1 '3438593020 41761' '3580149701 294'

	#{{{
	${cat} <<-'_EOT' > ./t.mbox
	From tom@reply-to.example Thu Oct 26 03:15:55 2017
	Date: Wed, 25 Oct 2017 21:15:46 -0400
	From: tom <tom@i-i.example>
	To: Steffen Nurpmeso <steffen@sdaoden.eu>
	Cc: tom <tom@i-i.example>
	Subject: Re: xxxx yyyyyyyy configure does not really like a missing zzzzz
	Message-ID: <20171026011546.GA11643@i-i.example>
	Reply-To: tom@i-i.example
	References: <20171025214601.T2pNd%steffen@sdaoden.eu>
	In-Reply-To: <20171025214601.T2pNd%steffen@sdaoden.eu>
	Status: R
	
	The report's useful :-)
	_EOT
	#}}}

	# Let us test In-Reply-To: removal starts a new thread..  This needs adjustment of *stealthmua*
	argadd='-Sstealthmua=noagent -Shostname'

	printf 'reply 1\nthread\n!.\n' |
		${MAILX} ${ARGS} -Sescape=! -Smta=test://t2_11 -Sreply-to-honour \
			${argadd} -Rf ./t.mbox > ${E0} 2>&1
	cke0 2 0 ./t2_11 '2353938658 499'

	printf 'reply 1\nnew <- thread!\n!||%s -e "%s"\n!.\n' \
			"${sed}" '/^In-Reply-To:/d' |
		${MAILX} ${ARGS} -Sescape=! -Smta=test://t2_11 -Sreply-to-honour \
			${argadd} -Rf ./t2_11 > ${E0} 2>&1
	cke0 3 0 ./t2_11 '2699379722 903'

	printf 'reply 2\nold <- new <- thread!\n!.\n' |
		${MAILX} ${ARGS} -Sescape=! -Smta=test://t2_11 -Sreply-to-honour \
			${argadd} -Rf ./t2_11 > ${E0} 2>&1
	cke0 4 0 ./t2_11 '2796872866 1467'

	printf 'reply 3\nnew <- old <- new <- thread!\n!|| %s -e "%s"\n!.\n' \
			"${sed}" '/^In-Reply-To:/d' |
		${MAILX} ${ARGS} -Sescape=! -Smta=test://t2_11 -Sreply-to-honour \
			${argadd} -Rf ./t2_11 > ${E0} 2>&1
	cke0 5 0 ./t2_11 '2994852735 1885'

	# And follow-up testing whether changing In-Reply-To: to - starts a new
	# thread with only the message being replied-to.

	printf 'reply 1\nthread with only one ref!\n!||%s -e "%s"\n!.\n' \
			"${sed}" 's/^In-Reply-To:.*$/In-Reply-To:-/' |
		${MAILX} ${ARGS} -Sescape=! -Smta=test://t2_11 -Sreply-to-honour \
			${argadd} -Rf ./t2_11 > ${E0} 2>&1
	cke0 6 0 ./t2_11 '4176287335 2453'

	t_epilog "${@}"
} #}}}

t_pipe_handlers() { #{{{
	t_prolog "$@"

	if have_feat cmd-fop; then :; else
		t_echoskip '[!CMD_FOP]'
		t_epilog "$@"
		return
	fi

	# "Test for" [d6f316a] (Gavin Troy)
	printf "m ./t1\n~s subject1\nEmail body\n~.\nfi ./t1\np\nx\n" |
		$MAILX $ARGS $ADDARG_UNI -Spipe-text/plain="?* $cat" > ./t2 2>$E0
	ck 1 0 ./t1 '3942990636 118'
	cke0 2 - ./t2 '3951695530 170'

	printf "m ./t3_7\n~s subject2\n~@%s\nBody2\n~.\nFi ./t3_7\nmimeview\nx\n" "${TOPDIR}snailmail.jpg" |
		$MAILX $ARGS $ADDARG_UNI -S 'pipe-text/plain=?' \
			-S 'pipe-image/jpeg=?=&?'\
'trap \"'"$rm"' -f '\ '\\"$MAILX_FILENAME_TEMPORARY\\"\" EXIT;'\
'trap \"trap \\\"\\\" INT QUIT TERM; exit 1\" INT QUIT TERM;'\
'{ echo C=$MAILX_CONTENT;'\
'echo C-E=$MAILX_CONTENT_EVIDENCE;'\
'echo E-B-U=$MAILX_EXTERNAL_BODY_URL;'\
'echo F=$MAILX_FILENAME;'\
'echo F-G=not testable MAILX_FILENAME_GENERATED;'\
'echo F-T=not testable MAILX_FILENAME_TEMPORARY;'\
''"$cksum"' < \"$MAILX_FILENAME_TEMPORARY\" |'\
''"$sed"' -e "s/[	 ]\{1,\}/ /g"; } > ./t4-x 2>&1;'"$mv"' ./t4-x ./t4-y' \
		> ./t4 2>$E0
	ck 3 0 ./t3_7 '686702965 13437'
	cke0 4 - ./t4 '4176760868 495'
	ckasync 4-hdl - ./t4-y '144517347 151'

	# Keep $MBOX..
	if [ -z "$ln" ]; then
		t_echoskip '[!5:ln(1) not found]'
	else
		# Let us fill in tmpfile, test auto-deletion
		printf 'Fi ./t3_7\nmimeview\n>v fop stat .t5.one-link\n'\
'eval se "$v";ec "should be $st_nlink link"\nx\n' |
			$MAILX $ARGS $ADDARG_UNI -S 'pipe-text/plain=?' \
				-S 'pipe-image/jpeg=?=++?'\
'echo C=$MAILX_CONTENT;'\
'echo C-E=$MAILX_CONTENT_EVIDENCE;'\
'echo E-B-U=$MAILX_EXTERNAL_BODY_URL;'\
'echo F=$MAILX_FILENAME;'\
'echo F-G=not testable MAILX_FILENAME_GENERATED;'\
'echo F-T=not testable MAILX_FILENAME_TEMPORARY;'\
"$ln"' -f $MAILX_FILENAME_TEMPORARY .t5.one-link;'\
''"$cksum"' < \"$MAILX_FILENAME_TEMPORARY\" |'\
''"$sed"' -e "s/[	 ]\{1,\}/ /g"' \
			> ./t5 2>$E0
		cke0 5 0 ./t5 '604845616 663'

		# Fill in ourselves, test auto-deletion
		printf 'Fi ./t3_7\nmimeview\n>v fop stat .t6.one-link\n'\
'eval se "$v";ec "should be $st_nlink link"\nx\n' |
			$MAILX $ARGS $ADDARG_UNI -S 'pipe-text/plain=?' \
				-S 'pipe-image/jpeg=?++?'\
"$cat"' > $MAILX_FILENAME_TEMPORARY;'\
'echo C=$MAILX_CONTENT;'\
'echo C-E=$MAILX_CONTENT_EVIDENCE;'\
'echo E-B-U=$MAILX_EXTERNAL_BODY_URL;'\
'echo F=$MAILX_FILENAME;'\
'echo F-G=not testable MAILX_FILENAME_GENERATED;'\
'echo F-T=not testable MAILX_FILENAME_TEMPORARY;'\
"$ln"' -f $MAILX_FILENAME_TEMPORARY .t6.one-link;'\
''"$cksum"' < \"$MAILX_FILENAME_TEMPORARY\" |'\
''"$sed"' -e "s/[	 ]\{1,\}/ /g"' \
			> ./t6 2>$E0
		cke0 6 0 ./t6 '604845616 663'

		# And the same, via copiousoutput (fake)
		printf 'Fi ./t3_7\np\n>v fop stat .t7.one-link\n'\
'eval se "$v";ec "should be $st_nlink link"\nx\n' |
			$MAILX $ARGS $ADDARG_UNI -S 'pipe-text/plain=?' \
				-S 'pipe-image/jpeg=?*++?'\
"$cat"' > $MAILX_FILENAME_TEMPORARY;'\
'echo C=$MAILX_CONTENT;'\
'echo C-E=$MAILX_CONTENT_EVIDENCE;'\
'echo E-B-U=$MAILX_EXTERNAL_BODY_URL;'\
'echo F=$MAILX_FILENAME;'\
'echo F-G=not testable MAILX_FILENAME_GENERATED;'\
'echo F-T=not testable MAILX_FILENAME_TEMPORARY;'\
"$ln"' -f $MAILX_FILENAME_TEMPORARY .t7.one-link;'\
''"$cksum"' < \"$MAILX_FILENAME_TEMPORARY\" |'\
''"$sed"' -e "s/[	 ]\{1,\}/ /g"' \
			> ./t7 2>$E0
		cke0 7 0 ./t7 '2698061312 679'
	fi

	## Extension chains, type-markers (note: "linked" by t_mimetype()!!)

	tmt='#
unmimetype *
mimetype application/y-unix-readme README INSTALL TODO COPYING NEWS
mimetype application/y-tar-gz tgz tar.gz
mimetype application/y-ma-tar-gz ma.tar.gz
mimetype application/y-x-ma-tar-gz x.ma.tar.gz
mimetype application/y-fun x.tar
mimetype application/y-xfun x
mimetype application/y-tar  tar
mimetype application/y-gzip  tgz gz emz
mimetype "$x" application/x-unix-readme README INSTALL TODO COPYING NEWS
mimetype "$x" application/x-tar-gz tgz tar.gz
mimetype "$x" application/x-ma-tar-gz ma.tar.gz
mimetype "$x" application/x-x-ma-tar-gz x.ma.tar.gz
mimetype "$x" application/x-fun x.tar
mimetype "$x" application/x-xfun x
mimetype "$x" application/x-tar	tar
mimetype "$x" application/x-gzip  tgz gz emz
'

	tfs='README x.gz x.ma.tar.gz x.tar x.tar.gz y.x.ma.tar.gz .x .x.ma.tar.gz .x.tar y.x.tar x.x NEWS'

	for f in $tfs; do printf 'body '$f'\n' > ./$f; done

	printf 'm ./t11\nLine1\n~@ %s\n~.\nxit' "$tfs" | $MAILX $ARGS -S x -Y "$tmt" > ./t10 2>$E0
	ck0e0 10 0 ./t10
	ck 11 - ./t11 '567955322 2176'

	printf 'type\nxit' | $MAILX $ARGS -S x -Y "$tmt" -Rf ./t11 > ./t12 2>$E0
	cke0 12 0 ./t12 '1737171988 2390'

	# base handler: text
	printf 'type\nxit' | $MAILX $ARGS -S x=? -Y "$tmt" -Rf ./t11 > ./t13 2>$E0
	cke0 13 0 ./t13 '2402061837 1859'

	# handler-only, text: text
	printf 'type\nxit' | $MAILX $ARGS -S x='?only-handler,t' -Y "$tmt" -Rf ./t11 > ./t14 2>$E0
	cke0 14 0 ./t14 '2402061837 1859'

	# handler-only, no text: unhandled
	printf 'type\nxit' | $MAILX $ARGS -S x='?o' -Y "$tmt" -Rf ./t11 > ./t15 2>$E0
	cke0 15 0 ./t15 '1737171988 2390'

	# hdl-only type-marker is *not* honoured when sending
	printf 'm ./t21\nLine1\n~@ %s\n~.\nxit' "$tfs" | $MAILX $ARGS -S x='?o' -Y "$tmt" > ./t20 2>$E0
	ck0e0 20 0 ./t20
	ck 21 - ./t21 '3051683085 2176'

	printf 'type\nxit' | $MAILX $ARGS -S x -Y "$tmt" -Rf ./t21 > ./t22 2>$E0
	cke0 22 0 ./t22 '1367388189 2390'

	printf 'type\nxit' | $MAILX $ARGS -S x=? -Y "$tmt" -Rf ./t21 > ./t23 2>$E0
	cke0 23 0 ./t23 '1367388189 2390'

	printf 'type\nxit' |
		$MAILX $ARGS -Sx -Y "$tmt" \
		-Y 'mimetype ?o,t application/y-ma-tar-gz ma.tar.gz' \
		-Y 'mimetype ?t,only-handler application/x-x-ma-tar-gz x.ma.tar.gz' \
		-Y 'mimetype ?t application/x-unix-readme README' \
		-Rf ./t21 > ./t24 2>$E0
	cke0 24 0 ./t24 '4241547105 2311'

	# .. and * still needs a handler
	printf 'type\nxit' |
		$MAILX $ARGS -Sx -S mime-counter-evidence=0b0110 -Y "$tmt" \
		-Y 'mimetype ?only-handler,t application/z-ma-tar-gz ma.tar.gz' \
		-Y 'mimetype ?t,o application/z-x-ma-tar-gz x.ma.tar.gz' \
		-Y 'mimetype ?t application/z-unix-readme README' \
		-Y 'mimetype ?o application/z-xfun x' \
		-Y 'mimetype ?o application/z-fun x.tar' \
		-S pipe-application/z-fun="?* echo in; $cat; echo out" \
		-Rf ./t21 > ./t25 2>$E0
	cke0 25 0 ./t25 '1303101797 2473'

	# ~ enforces plain/txt
	printf 'd�deld�' > INSTALL
	printf 'm ./t27\nLine1\n~@ %s\n~.\nxit' "$tfs INSTALL" |
		$MAILX $ARGS -S x='?send-text' -Y "$tmt" -S ttycharset-detect=latin1 -Siconv-disable > ./t26 2>$E0
	ck0e0 26 0 ./t26
	ck 27 - ./t27 '860307946 2493'

	t_epilog "$@"
} #}}}

t_mailcap() { #{{{
	t_prolog "${@}"

	if have_feat mailcap; then :; else
		t_echoskip '[!MAILCAP]'
		t_epilog "${@}"
		return
	fi

	#{{{
	${cat} <<-'_EOT' > ./t.mailcap
text/html; lynx -dump %s; copiousoutput; nametemplate=%s.html
application/pdf; /Applications/Preview.app/Contents/MacOS/Preview %s;\
  nametemplate=%s.pdf;\
  test = [ "${OSTYPE}" = darwin ]
application/pdf;\
  infile=%s\;   \
	 trap "rm -f ${infile}" EXIT\;   \
	 trap "exit 75" INT QUIT TERM\;   \
	 mupdf "${infile}";\
  test = [ -n "${DISPLAY}" ];\
  nametemplate = %s.pdf; x-mailx-async
application/pdf; pdftotext -layout %s -; nametemplate=%s.pdf; copiousoutput
application/*; echo "This is \\"%t\\" but    \
	  is 50 \% Greek to me" \; < %s head -c 1024 | cat -vet; \
	  description=" this is\;a \"wildcard\" match, no trailing quote!		;\
	copiousoutput; x-mailx-noquote

	 
												 ;
bummer/hummer;;
application/postscript; ps-to-terminal %s;\ needsterminal
application/postscript; ps-to-terminal %s; \compose=idraw %s
x-be2; the-cmd %s; \
  print=print-cmd %s ; \
				copiousoutput				  ;			\
  compose=compose-cmd -d %s ; \
						 textualnewlines;		\
  composetyped = composetyped-cmd -dd %s ; \
	 x-mailx-noquote ;\
  edit=edit-cmd -ddd %s; \
  description = a\;desc;\
  nametemplate=%s.be2;\
  test							  =					  this is "a" test ;  \
	 x-mailx-test-once ;\
  x11-bitmap = x11-bitmap.bpm;;;;;
application/*; echo "is \"%t\" \
  50 \% Greek" \; cat %s; copiousoutput; \; description="catch-all buddy";
audio/*; showaudio;compose=%n
image/jpeg; showpicture -viewer xv %s
image/*; showpicture %s
message/partial; showpartial %s %{id} %{number} %{total}
application/postscript ; lpr %s ; label="PS File";\
	compose="getx PS %s"
application/atomicmail; atomicmail %s ; needsterminal
application/andrew-inset;		ezview %s ; copiousoutput;\
	edit=ez -d %s; compose="ez -d %s"; label="Andrew i/d"
text/richtext; xy iso-8859-1 -e richtext -p %s; \
	test=test "`echo %{charset} | tr A-Z a-z`"  = iso-8859-1; copiousoutput
text/plain; xy iso-8859-1 %s;\
	test=test "`echo %{charset} | tr A-Z a-z`" = iso-8859-1; copiousoutput
text/richtext; rich %s %{not-closed; copiousoutput
default; cat %s; copiousoutput
_EOT
	${chmod} 0644 ./t.mailcap
	#}}}

	printf 'm;echo =1/$?;m c;echo =2/$?;
			mailca loa;echo =3/$?;mailc s;echo =4/$?' |
		MAILCAPS=./t.mailcap ${MAILX} -X'commandalias m mailcap' ${ARGS} \
			> ./t1 2>${EX}
	ck 1 0 ./t1 '2012114724 3064' '3981551532 2338'

	##

	echo 'From me with love' | ${MAILX} ${ARGS} -s sub1 ./t3_7 >${E0} 2>&1
	cke0 3 0 ./t3_7 '571811717 230'

	# For reproducability, one pseudo check with cat(1) and mv(1)
	${cat} << '__EOT' > ./t.mailcap
text/plain; echo p-1-1\;< %s cat\;echo p-1-2;\
		test=echo X >> ./t.errmc\; [ -n "$XY" ];x-mailx-test-once
text/plain; echo p-2-1\;< %s cat\;echo p-2-2;\
		test=echo Y >> ./t.errmc\;[ -z "$XY" ]
text/plain; { file=%s\; echo p-3-1 = ${file##*.}\;\
         </dev/null cat %s\;echo p-3-2\; } > ./t-x\; mv -f ./t-x ./t-asy;\
		test=[ -n "$XY" ];nametemplate=%s.txt;x-mailx-async
text/plain; echo p-4-1\;cat\;echo p-4-2;copiousoutput
__EOT

	</dev/null MAILCAPS=./t.mailcap TMPDIR=$(${pwd}) \
	${MAILX} ${ARGS} -Snomailcap-disable -Y '\mailcap' -Rf ./t3_7 > ./t4.virt 2>${E0}
	cke0 4.virt 0 ./t4.virt '2992597441 455'

	# Same with real programs
	printf '#
text/plain; echo p-1-1\\;< %%s %s\\;echo p-1-2;\\
		test=echo X >> ./t.errmc\\; [ -n "$XY" ];x-mailx-test-once
text/plain; echo p-2-1\\;< %%s %s\\;echo p-2-2;\\
		test=echo Y >> ./t.errmc\\;[ -z "$XY" ]
text/plain; { file=%%s\\; echo p-3-1 = ${file##*.}\\;\\
			</dev/null %s %%s\\;echo p-3-2\\; } > ./t-x\\; %s -f ./t-x ./t-asy;\\
		test=[ -n "$XY" ];nametemplate=%%s.txt;x-mailx-async
text/plain; echo p-4-1\\;%s\\;echo p-4-2;copiousoutput
	' "${cat}" "${cat}" "${cat}" "${mv}" "${cat}" > ./t.mailcap

	</dev/null MAILCAPS=./t.mailcap TMPDIR=$(${pwd}) \
	${MAILX} ${ARGS} -Snomailcap-disable -Y '#
\echo =1
\mimeview
\echo =2
\environ set XY=yes
\mimeview
\echo =3
\type
\echo =4
' \
		-Rf ./t3_7 > ./t4 2>${E0}
	cke0 4 0 ./t4 '2796785744 837'
	ck 6 - ./t.errmc '2376112102 6'
	ckasync 7 - ./t-asy '3913344578 37'

	# "Binary data"; ensure all possible temporary file / nametemplate
	# etc. paths are taken: avoid 2nd e7a60732c1906aefe4755fd61c5ffa81eeca0af0

	printf 'dubo�om' > ./tatt.pdf
	printf 'du' | ${MAILX} ${ARGS} -a ./tatt.pdf -s test ./t8_9 >${E0} 2>&1
	cke0 8 0 ./t8_9 '761199910 645'

	#{{{
	printf '#
# stdin
application/pdf; echo p-1-1\\;%s\\;echo p-1-2;	test=[ "$XY" = "" ]
# tmpfile, no template
application/pdf; echo p-2-1\\;< %%s %s\\;echo p-2-2;	test	=	[ "$XY" = two ]
# tmpfile, template
application/pdf; echo p-3-1\\;< %%s %s\\;echo p-3-2; test=[ "$XY" = three ];\\
	nametemplate=%%s.txt
# tmpfile, template, async
application/pdf; { file=%%s \\; echo p-4-1 = ${file##*.}\\;\\
			</dev/null %s %%s\\;echo p-4-2\\; } > ./t-x\\; %s -f ./t-x ./t-asy;\\
		test=[ "$XY" = four ]  ; nametemplate	=	 %%s.txt  ; x-mailx-async
# copious,stdin
application/pdf; echo p-5-1\\;%s\\;echo p-5-2;	test=[ "$XY" = 1 ];\\
	copiousoutput
# copious, tmpfile, no template
application/pdf; echo p-6-1\\;< %%s %s\\;echo p-6-2;	test = [ "$XY" = 2 ];\\
	copiousoutput
# copious, tmpfile, template
application/pdf; echo p-7-1\\;< %%s %s\\;echo p-7-2;test = [ "$XY" = 3 ];\\
	nametemplate=%%s.txt; copiousoutput
	' "${cat}" "${cat}" "${cat}" "${cat}" "${mv}" "${cat}" "${cat}" "${cat}" \
	> ./t.mailcap
	#}}}

	#{{{
	</dev/null XY= MAILCAPS=./t.mailcap TMPDIR=$(${pwd}) \
	${MAILX} ${ARGS} -Snomailcap-disable -Y '#
\echo =1
\mimeview
\echo =2
\environ set XY=two
\mimeview
\echo =3
\environ set XY=three
\mimeview
\echo =4
\environ set XY=four
\mimeview
\echo =5
\environ set XY=1
\type
\echo =6
\environ set XY=2
\type
\echo =7
\environ set XY=3
\type
\echo =8
' \
		-Rf ./t8_9 > ./t9 2>${E0}
	#}}}
	cke0 9 0 ./t9 '488019350 3857'
	ckasync 11 - ./t-asy '842146666 27'

	# x-mailx-last-resort, x-mailx-ignore

	printf 'in a pdf\n' > ./tatt.pdf
	printf 'du\n' | ${MAILX} ${ARGS} -a ./tatt.pdf -s test ./t12_13 >${E0} 2>&1
	cke0 12 0 ./t12_13 '192796029 562'

	printf '#
# stdin
application/pdf;echo hidden;x-mailx-ignore
application/pdf;echo hidden;copiousoutput;x-mailx-ignore
application/pdf; echo pre\\;%s\\;echo post; x-mailx-last-resort; test = [ -z "$XY" ]
application/pdf; echo "%%s" >./t14_1\\;echo "$MAILX_FILENAME_TEMPORARY" >./t14_2\\;echo ,; x-mailx-last-resort
	' "${cat}" > ./t.mailcap

	#{{{
	</dev/null XY= MAILCAPS=./t.mailcap TMPDIR=$(${pwd}) \
	${MAILX} ${ARGS} -Snomailcap-disable -Y '#
\echo =1
\mimeview
\echo =2
\mimetype ?t application/pdf	pdf
\mimeview
\echo =3
\type
\echo =4
\unmimetype application/pdf
\mimeview
\echo =5
\mimetype application/pdf pdf
\environ set XY=y
\mimeview
\echo =6
' \
		-Rf ./t12_13 > ./t13 2>${E0}
	#}}}
	cke0 13 0 ./t13 '3822219561 2348'
	${cmp} ./t14_1 ./t14_2 >/dev/null 2>&1; ck_ex0 14-estat ${?}

	#
	gpmX from 'ex@am.ple' subject sub > ./t.mbox
	printf 'text;echo "t<%%t> cset<%%{charset}> bnd<%%{boundary}>"\n' > ./t.mailcap
	</dev/null MAILCAPS=./t.mailcap ${MAILX} ${ARGS} -Snomailcap-disable -Y mimeview -Rf ./t.mbox > ./t15 2>${EX}
	ck 15 0 ./t15 '3038893485 783' '3916321356 85'

	t_epilog "${@}"
} #}}}
#}}}

# Unclassified rest {{{
t_bang() { #{{{
	t_prolog "$@"

	gm > ./t.mbox

	$cat > ./t.dat <<'_EOT'
var bang-data ? ^ERRNAME
!echo f:a\!b!c
var bang-data ? ^ERRNAME
!echo f:d\!e!f
var bang-data ? ^ERRNAME
_EOT

	x() {
		</dev/null $MAILX $ARGS -Rf -$2 '
define fn {
	var bang-data ? ^ERRNAME
	!echo fn:1\!2!3
	var bang-data ? ^ERRNAME
	!echo fn:4\!5!6
	var bang-data ? ^ERRNAME
}
se '$3'
var bang-data ? ^ERRNAME
!echo 1
var bang-data ? ^ERRNAME
!echo 2\!3!4\!5!6
var bang-data ? ^ERRNAME
!echo 7\!8!9
var bang-data ? ^ERRNAME
call fn
source ./t.dat
'$5'
mail a@b
~:var bang-data ? ^ERRNAME
~!echo a\!b!c
~:var bang-data ? ^ERRNAME
~!echo d\!e!f
~:var bang-data ? ^ERRNAME
~i bang-data
~.
call fn
source ./t.dat
#		' ./t.mbox > ./t$1 2>$E0
		cke0 $1 0 ./t$1 "$4"
	}
	x 1 X bang '2411036821 432' 'xit'
	x 2 X nobang '2411036821 432' 'xit'

	x 3 Y bang '1851017349 1768' '#'
	x 4 Y nobang '1388161438 1108' '#'

	t_epilog "$@"
} #}}}

t_colour() { #{{{
	t_prolog "$@"

	if have_feat colour; then :; else
		t_echoskip '[!COLOUR]'
		t_epilog "$@"
		return
	fi

	$cat > t.in <<'_EOT'
colour 256 mle-position fg=203,ft=reverse
colou 256 mle-prompt fg=203
colo 256 mle-error bg=124

col iso mle-position fg=brown,ft=bold
\col iso mle-prompt fg=brown
\col iso mle-error bg=red

\col mono mle-position ft=reverse
\col mono mle-prompt ft=bold
\col mono mle-error ft=reverse

\col 256 sum-dotmark fg=204,ft=bold dot
\col 256 sum-header fg=39 older

\col iso sum-dotmark ft=reverse,fg=brown dot
\col iso sum-header fg=brown dot

\col mono sum-dotmark ft=bold,ft=reverse dot
\col mono sum-header ft=bold dot

\col 256 view-from_ fg=142
\col 256 view-header fg=214,ft=bold from,subject
\col 256 view-header fg=219
\col 256 view-msginfo fg=76,ft=bold
\col 256 view-partinfo fg=76 #161

\col iso view-from_ fg=red
\col iso view-header fg=white author,from,sender,subject
\col iso view-header fg=brown
\col iso view-msginfo fg=green
\col iso view-partinfo fg=brown

\col mono view-header ft=bold author,from,sender,subject
\col mono view-msginfo ft=reverse,ft=underline
\col mono view-partinfo  ft=bold,ft=underline
_EOT

	<< '_EOT' $MAILX $ARGS > ./t1 2>$EX
\so ./t.in
\ec =1=:$?:$^ERRNAME

\col
\ec =2=:$?:$^ERRNAME
\uncolo* *
\ec =3=:$?:$^ERRNAME
\col
\ec =4=:$?:$^ERRNAME
\uncolo* *
\ec =5=:$?:$^ERRNAME

\so ./t.in
\ec =6=:$?:$^ERRNAME

\col mono
\ec =7=:$?:$^ERRNAME
\uncolo mono *
\ec =8=:$?:$^ERRNAME
\col mono
\ec =9=:$?:$^ERRNAME

\col iso
\ec =10=:$?:$^ERRNAME
\uncolo iso *
\ec =11=:$?:$^ERRNAME
\col iso
\ec =12=:$?:$^ERRNAME

\col 256
\ec =13=:$?:$^ERRNAME
\uncolo 256 *
\ec =14=:$?:$^ERRNAME
\col 256
\ec =15=:$?:$^ERRNAME

\col
\ec =16=:$?:$^ERRNAME
\uncolo* *
\ec =17=:$?:$^ERRNAME

\so ./t.in
\ec =18=:$?:$^ERRNAME

\uncolo iso view-from_
\ec =19=:$?:$^ERRNAME
\uncolo iso view-header
\ec =20=:$?:$^ERRNAME

\uncolo 256 view-partinfo
\ec =21=:$?:$^ERRNAME
\uncolo 256 view-header from,subject
\ec =22=:$?:$^ERRNAME
\uncolo 256 sum-header older
\ec =23=:$?:$^ERRNAME

\uncolo mono sum-dotmark dot
\ec =24=:$?:$^ERRNAME
\uncolo mono sum-header dot
\ec =25=:$?:$^ERRNAME
\uncolo mono sum-header
\ec =26=:$?:$^ERRNAME

\col
\ec =27=:$?:$^ERRNAME
_EOT
	ck 1 0 ./t1 '2856600753 3558' '634243129 69'

	t_epilog "$@"
} #}}}

t_headerorder() { #{{{
	t_prolog "$@"

	#{{{
	<< '__EOT' $MAILX $ARGS > ./t1 2>$EX
commandali ca commandali
ca ho headerorder
ca uho unheaderorder
ca x ec '"$!/$?/$^ERRNAME"'
ca y ec '"$!/$?/$^ERRNAME <$rv>"'
ec --0
ho;x
> rv ho;y
ho a;x
>rv ho;y
ho;x
ho b c d;x
>rv ho;y
ho;x
ec --1
uho a;x
>rv ho;y
ho;x
uho d;x
>rv ho;y
ho;x
uho b c;x
>rv ho;y
ho;x
ec --2
uho a;x
uho *;x
ec --3
ho a:b;x
ho;x
__EOT
	#}}}
	ck 1 0 ./t1 '3851941477 397' '658024245 159'

	t__x1_msg > ./tx.in

	#{{{
	<< '__EOT' $MAILX $ARGS -Smta=test://t2 -Sescape=! > $EX 2>&1
commanda x ec '"$!/$?/$^ERRNAME"'
Fi ./tx.in
headerp type retain from to cc subject message-id date
se quote=headers
r
!Q 1
!:x
!m 1
!:x
!f 1
!:x
!.
headero date
r
!Q 1
!:x
!m 1
!:x
!f 1
!:x
!.
headero subject cc to
r
!Q 1
!:x
!m 1
!:x
!f 1
!:x
!.
unheaderp type retain *
r
!Q 1
!:x
!m 1
!:x
!f 1
!:x
!.
unheadero *
headerp forward retain from to cc subject date
forward a@b
!Q 1
!:x
!m 1
!:x
!f 1
!:x
!.
headero date cc to from
forward a@b
!Q 1
!:x
!m 1
!:x
!f 1
!:x
!.
unheaderp forward retain *
forward a@b
!Q 1
!:x
!m 1
!:x
!f 1
!:x
!.
__EOT
	#}}}
	ck 2 0 ./t2 '3353868925 12488' '2486761787 546'

	#{{{
	<< '__EOT' $MAILX $ARGS > ./t3 2>$E0
commanda x ec '"$!/$?/$^ERRNAME"'
Fi ./tx.in
headero subject date cc to
t
se cols=25
t
se cols=10
t
se cols=2
t
__EOT
	#}}}
	cke0 3 0 ./t3 '2517065012 2085'

	t_epilog "$@"
} #}}}

t_top() { #{{{
	t_prolog "${@}"

	gm sub top1 to 1 from 1 cc 1 body 'body1-1
body1-2

body1-3
body1-4


body1-5
'	> ./t.mbox

	gm sub top2 to 1 from 1 cc 1 body 'body2-1
body2-2


body2-3


body2-4
body2-5
'	>> ./t.mbox

	${MAILX} ${ARGS} -Rf -Y '#
\top 1
\ec --- "$?/$^ERRNAME", 1; \se toplines=10
\top 1
\ec --- "$?/$^ERRNAME", 2; \se toplines=5
\headerpick top retain subject # For top
\headerpick type retain to subject # For Top
\top 1
\ec --- "$?/$^ERRNAME", 3; \se topsqueeze
\top 1 2
\ec --- "$?/$^ERRNAME", 4
\Top 1
\ec --- "$?/$^ERRNAME", 5
#	' ./t.mbox > ./t1 2>${E0}
	cke0 1 0 ./t1 '2556125754 705'

	t_epilog "${@}"
} #}}}

t_urlcodec() { #{{{
	t_prolog "$@"

	#{{{
	<< '__EOT' $MAILX $ARGS > ./t1 2>$E0
commandalias x ec '"$?/$^ERRNAME <$r>"'
se r
urlcodec decode L%20a%20g%20
x
urlc encode L a g 
x
>r urlc dec L%20a%20g%20
x
>r urlc enc L a g 
x
>r urlc d %7e%2fL%20%5ba%5D%20g/%20/
x
>r urlc e ~/L [a] g/ /
x
>r urlc e ./L [a] g/ /
x
>r urlc e -/L [a] g/ /
x
>r urlc pathdecode %7e%2fL%20%5ba%5D%20g%2f%20%2F
x
>r urlc pathencode ~/L [a] g/ / 
x
eval >r urlc pd $r; x
>r urlc pdecode -%2fL%20%5ba%5D%20g%2f%20%2F
x
>r urlc pencode -/L [a] g/ / 
x
eval >r urlc pd $r; x
>r urlc pd .%2fL%20%5ba%5D%20g%2f%20%2F
x
>r urlc pe ./L [a] g/ / 
x
eval >r urlc pd $r; x
__EOT
	#}}}
	cke0 1 0 ./t1 '2247124165 460'

	t_epilog "$@"
} #}}}

# xxx Note: t_z() was the first test (series) written.  Today many
# xxx aspects are (better) covered by other tests above, some are not.
# xxx At some future date and time, convert the last remains not covered
# xxx elsewhere to a real t_* test and drop it
t_z() { #{{{
	t_prolog "${@}"

	# Test for [260e19d] (Juergen Daubert)
	echo body | ${MAILX} ${ARGS} ./t1 > ${E0} 2>&1
	cke0 4 0 ./t1 '2948857341 94'

	# "Test for" [c299c45] (Peter Hofmann) TODO shouldn't end up QP-encoded?
	${awk} 'BEGIN{
		for(i = 0; i < 10000; ++i)
			printf "\xC3\xBC"
			#printf "\xF0\x90\x87\x90"
		}' | ${MAILX} ${ARGS} ${ADDARG_UNI} -s TestSubject ./t7 >${E0} 2>&1
	cke0 7 0 ./t7 '3909047397 61814'

	t_epilog "${@}"
} #}}}
#}}}

# OPT_TLS (basics, like S/MIME) {{{
t_s_mime() { #{{{
	t_prolog "${@}"

	# Only SHA-1 has files in [test-out]:, because only the digest name changes..
	case ${OSSL_SMIME_SIGN_DIGEST} in
	sha1) _s_mime_ck1='54262178 667' _s_mime_ck2='3545588265 963';;
	sha256) _s_mime_ck1='2533822102 669' _s_mime_ck2='1318545165 965';;
	sha3-256) _s_mime_ck1='2345929147 671' _s_mime_ck2='1295237037 967';;
	sha3-512) _s_mime_ck1='266374389 671' _s_mime_ck2='3372694243 967';;
	*)
		t_echoskip '[!SMIME:invalid setting of $OSSL_SMIME_SIGN_DIGEST]'
		t_epilog "${@}"
		return
		;;
	esac

	if have_feat smime; then :; else
		t_echoskip '[!SMIME]'
		t_epilog "${@}"
		return
	fi

	if t__tls_certs; then :; else
		t_echoskip '[!TLS certificate setup]'
		t_epilog "${@}"
		return
	fi

	#{{{
	doit() {
		if [ -z "${2}" ]; then
			_pass=
			_f=client
		else
			_pass='-S password-test@localhost.smime-cert-key='${2}
			_osslreq=
			_f=client-pass
		fi

		# Sign/verify
		echo bla | ${MAILX} ${ARGS} \
			-Ssmime-sign -Ssmime-sign-cert=./${_f}-pair.pem \
			-Sfrom=test@localhost \
			-Ssmime-sign-digest=${OSSL_SMIME_SIGN_DIGEST} \
			${_pass} \
			-s 'S/MIME test' ./t.VERIFY >${E0} 2>&1
		ck_ex0 ${1}-1-estat
		${awk} '
			BEGIN{ skip=0 }
			/^Content-Description: /{skip = 2; print; next}
			/^$/{if(skip) --skip}
			{if(!skip) print}
		' < ./t.VERIFY > ./tverify
		cke0 ${1}-2 - ./tverify "${_s_mime_ck1}"

		printf 'verify\nx\n' |
		${MAILX} ${ARGS} -Ssmime-ca-file=./ca.pem -Serrexit -R -f ./t.VERIFY > ${EX} 2>${E0}
		cke0 ${1}-3 0 ${EX} '3648706870 36'
		openssl smime -verify -CAfile ./ca.pem -in ./t.VERIFY >>${E} 2>&1
		ck_ex0 ${1}-4

		# signing + encryption / decryption
		echo bla |
		${MAILX} ${ARGS} \
			-Smta=test://t.ENCRYPT \
			-Ssmime-force-encryption \
			-Ssmime-encrypt-recei@ver.com=./client2-cert.pem \
			-Ssmime-sign-digest=${OSSL_SMIME_SIGN_DIGEST} \
			-Ssmime-sign -Ssmime-sign-cert=./${_f}-pair.pem \
			-Sfrom=test@localhost \
			${_pass} \
			-s 'S/MIME test' recei@ver.com >${E0} 2>&1
		ck_ex0 ${1}-5-estat
		${sed} -e '/^$/,$d' < ./t.ENCRYPT > ${EX}
		cke0 ${1}-5 - ${EX} '1324731554 359'

		printf 'decrypt ./t.DECRYPT\nfi ./t.DECRYPT\nverify\nx\n' |
		${MAILX} ${ARGS} \
			-Ssmime-ca-file=./ca.pem -Ssmime-sign-cert=./client2-pair.pem \
			-Serrexit -R -f ./t.ENCRYPT > ${EX} 2>${E0}
		${sed} -e 's/file\] [0-9]* bytes/file] .... bytes/' < ${EX} > ${EX}.x
		${mv} ${EX}.x ${EX}
		cke0 ${1}-6 0 ${EX} '1623989744 68'
		${awk} '
			BEGIN{skip=0}
			/^Content-Description: /{skip = 2; print; next}
			/^$/{if(skip) --skip}
			{if(!skip) print}
		' < ./t.DECRYPT > ${EX}
		cke0 ${1}-7 - ${EX} "${_s_mime_ck2}"

		{ openssl smime -decrypt -inkey ./client2-key.pem -in ./t.ENCRYPT |
			openssl smime -verify -CAfile ./ca.pem; } >>${E} 2>&1
		ck_ex0 ${1}-8 # XXX pipe..

		# (without signing)
		${rm} ./t.ENCRYPT
		echo bla | ${MAILX} ${ARGS} \
			-Smta=test://t.ENCRYPT -Ssmime-force-encryption \
			-Ssmime-encrypt-recei@ver.com=./client2-cert.pem \
			-Sfrom=test@localhost \
			-s 'S/MIME test' recei@ver.com >${E0} 2>&1
		ck_ex0 ${1}-9-estat
		${sed} -e '/^$/,$d' < ./t.ENCRYPT > ${EX}
		cke0 ${1}-9 - ${EX} '1324731554 359'

		# Note: deduce from *sign-cert*, not from *from*!
		printf 'decrypt ./tdecrypt\nx\n' |
			${MAILX} ${ARGS} \
			-Ssmime-sign-cert-recei@ver.com=./client2-pair.pem \
			-Serrexit -R -f ./t.ENCRYPT > ${EX} 2>${E0}
		cke0 ${1}-10 0 ${EX} '3082658999 30'
		ck ${1}-10-dec 0 ./tdecrypt '3114464078 454'

		openssl smime -decrypt -inkey ./client2-key.pem -in ./t.ENCRYPT >>${E} 2>&1
		ck_ex0 ${1}-11

		${rm} -f tencrypt t.ENCRYPT tdecrypt t.DECRYPT tverify t.VERIFY
		unset _z _pass _osslreq
	}
	#}}}

	doit unprot
	doit passwd client-key-pass

	t_epilog "${@}"
} #}}}
#}}}

# OPT_NET_TEST {{{
t_net_pop3() { #{{{ TODO TLS tests OAUTH etc, then also EXTERN*
	t_prolog "$@"

	if [ -n "${TESTS_NET_TEST}" ] && have_feat pop3; then :; else
		t_echoskip '[!NET_TEST or !POP3]'
		t_epilog "$@"
		return
	fi

	pop3_logged_in() { #{{{
		printf '\002
+OK Logged in.
\001
STAT
\002
+OK 2 506
\001
LIST 1
\002
+OK 1 258
\001
LIST 2
\002
+OK 2 248
\001
TOP 1 0
\002
+OK
Return-Path: <steffen@kdc.localdomain>
Delivered-To: root@localhost
Date: Fri, 16 Aug 2019 19:46:20 +0200
From: steffen@kdc.localdomain
To: root@localhost
Subject: The GSSAPI dance is done!
Message-ID: <20190816174620.LeViGqO2@kdc.localdomain>

.
\001
TOP 2 0
\002
+OK
Return-Path: <steffen@kdc.localdomain>
Delivered-To: root@localhost
Date: Sat, 17 Aug 2019 23:21:25 +0200
From: steffen@kdc.localdomain
To: root@localhost
Subject: Hi from FreeBSD
Message-ID: <20190817212125.28sI5X7c@kdc.localdomain>

.
\001
QUIT
\002
+OK Logging out.
'
	} #}}}

	# Authentication types {{{
	t__net_script t.sh pop3 -Spop3-auth=plain -Spop3-no-apop -Snopop3-use-starttls
	{ printf '\002
+OK Dovecot ready. <314.1.5d6ad59f.Rq8miBAdE0uUT/0GGKg2bA==@arch-2019>
\001
USER steffen
\002
+OK
\001
PASS Sway
' &&
		pop3_logged_in; } | ../net-test t.sh > ./t1 2>$E0
	cke0 1 0 ./t1 '3754674759 160'

	if have_feat tls-md5; then
		t__net_script t.sh pop3 -Spop3-auth=plain
		{ printf '\002
+OK Dovecot ready. <314.1.5d6ad59f.Rq8miBAdE0uUT/0GGKg2bA==@arch-2019>
\001
APOP steffen 4f66ea9bf092117b009b9f8d928c656d
' &&
			pop3_logged_in; } | ../net-test t.sh > ./t2 2>$E0
		cke0 2 0 ./t2 '3754674759 160'
	else
		t_echoskip '2:[!TLS-MD5]'
	fi

	if have_feat tls; then
		t__net_script t.sh pop3s -Spop3-auth=xoauth2 -Spop3-use-starttls
		{ printf '\002
+OK Dovecot ready. <314.1.5d6ad59f.Rq8miBAdE0uUT/0GGKg2bA==@arch-2019>
\001
AUTH XOAUTH2 dXNlcj1zdGVmZmVuAWF1dGg9QmVhcmVyIFN3YXkBAQ==
' &&
			pop3_logged_in; } | ../net-test -S t.sh > ./t3 2>$E0
		cke0 3 0 ./t3 '3754674759 160'

		t__net_script t.sh pop3 -Spop3-auth=xoauth2 -Spop3-use-starttls
		{ printf '\002
+OK Dovecot ready. <314.1.5d6ad59f.Rq8miBAdE0uUT/0GGKg2bA==@arch-2019>
\001
STLS
\003
+OK Begin TLS negotiation now.
\001
AUTH XOAUTH2 dXNlcj1zdGVmZmVuAWF1dGg9QmVhcmVyIFN3YXkBAQ==
' &&
			pop3_logged_in; } | ../net-test -s t.sh > ./t4 2>$E0
		cke0 4 0 ./t4 '3754674759 160'
	else
		t_echoskip '{3,4}:[!TLS]'
	fi
	#}}}

	t_epilog "$@"
} #}}}

t_net_imap() { #{{{ TODO TLS tests, then also EXTERN*
	t_prolog "$@"

	if [ -n "${TESTS_NET_TEST}" ] && have_feat imap; then :; else
		t_echoskip '[!NET_TEST or !IMAP]'
		t_epilog "$@"
		return
	fi

	imap_hello() { # {{{
		printf '\002
* OK [CAPABILITY IMAP4rev1 SASL-IR LOGIN-REFERRALS ID ENABLE IDLE LITERAL+ STARTTLS AUTH=PLAIN AUTH=LOGIN AUTH=CRAM-MD5 AUTH=GSSAPI AUTH=XOAUTH2 AUTH=EXTERNAL] Dovecot ready.
\001
T1 CAPABILITY
\002
* CAPABILITY IMAP4rev1 SASL-IR LOGIN-REFERRALS ID ENABLE IDLE LITERAL+ STARTTLS AUTH=PLAIN AUTH=LOGIN AUTH=CRAM-MD5 AUTH=GSSAPI AUTH=XOAUTH2 AUTH=EXTERNAL
T1 OK Pre-login capabilities listed, post-login capabilities have more.
'
	} # }}}

	imap_logged_in() { #{{{
		__xno1__=2
		[ $# -eq 1 ] && __xno1__=$1

		__xno2__=`add $__xno1__ 1`
		__xno3__=`add $__xno2__ 1`
		__xno4__=`add $__xno3__ 1`
		__xno5__=`add $__xno4__ 1`
		__xno6__=`add $__xno5__ 1`

		printf '\002
T%s OK [CAPABILITY IMAP4rev1 SASL-IR LOGIN-REFERRALS ID ENABLE IDLE SORT SORT=DISPLAY THREAD=REFERENCES THREAD=REFS THREAD=ORDEREDSUBJECT MULTIAPPEND URL-PARTIAL CATENATE UNSELECT CHILDREN NAME SPACE UIDPLUS LIST-EXTENDED I18NLEVEL=1 CONDSTORE QRESYNC ESEARCH ESORT SEARCHRES WITHIN CONTEXT=SEARCH LIST-STATUS BINARY MOVE SNIPPET=FUZZY PREVIEW=FUZZY LITERAL+ NOTIFY SPECIAL-USE] Logged in
\001
T%s EXAMINE "INBOX"
\002
* FLAGS (\\Answered \\Flagged \\Deleted \\Seen \\Draft)
* OK [PERMANENTFLAGS ()] Read-only mailbox.
* 2 EXISTS
* 0 RECENT
* OK [UNSEEN 2] First unseen.
* OK [UIDVALIDITY 1565715806] UIDs valid
* OK [UIDNEXT 38] Predicted next UID
T%s OK [READ-ONLY] Examine completed (0.001 + 0.000 secs).
\001
T%s FETCH 1:2 (FLAGS UID)
\002
* 1 FETCH (FLAGS (\\Seen) UID 36)
* 2 FETCH (FLAGS () UID 37)
T%s OK Fetch completed (0.001 + 0.000 secs).
\001
T%s FETCH 1:2 (RFC822.SIZE INTERNALDATE)
\002
* 1 FETCH (RFC822.SIZE 258 INTERNALDATE "16-Aug-2019 19:46:20 +0200")
* 2 FETCH (RFC822.SIZE 248 INTERNALDATE "17-Aug-2019 23:21:27 +0200")
T%s OK Fetch completed (0.001 + 0.000 secs).
\001
T%s UID FETCH 36:37 (RFC822.HEADER)
\002
* 1 FETCH (UID 36 RFC822.HEADER {253}
Return-Path: <steffen@kdc.localdomain>
Delivered-To: root@localhost
Date: Fri, 16 Aug 2019 19:46:20 +0200
From: steffen@kdc.localdomain
To: root@localhost
Subject: The GSSAPI dance is done!
Message-ID: <20190816174620.LeViGqO2@kdc.localdomain>

)
* 2 FETCH (UID 37 RFC822.HEADER {243}
Return-Path: <steffen@kdc.localdomain>
Delivered-To: root@localhost
Date: Sat, 17 Aug 2019 23:21:25 +0200
From: steffen@kdc.localdomain
To: root@localhost
Subject: Hi from FreeBSD
Message-ID: <20190817212125.28sI5X7c@kdc.localdomain>

)
T%s OK Fetch completed (0.001 + 0.000 secs).
\001
T%s LOGOUT
\002
* BYE Logging out
' \
		"$__xno1__" \
		"$__xno2__" "$__xno2__" \
		"$__xno3__" "$__xno3__" \
		"$__xno4__" "$__xno4__" \
		"$__xno5__" "$__xno5__" \
		"$__xno6__"
	} #}}}

	t__net_script t.sh imap -Simap-auth=plain -Snoimap-use-starttls
	{ imap_hello && printf '\001
T2 AUTHENTICATE PLAIN AHN0ZWZmZW4AU3dheQ==
' &&
		imap_logged_in; } | ../net-test t.sh > ./t0 2>$E0
	cke0 0 0 ./t0 '4233548649 160'

	t__net_script t.sh imap -Simap-auth=login -Snoimap-use-starttls
	{ imap_hello && printf '\001
T2 LOGIN "steffen" "Sway"
' &&
		imap_logged_in; } | ../net-test t.sh > "$MBOX" 2>$E0
	cke0 1 0 "$MBOX" '4233548649 160'

	if false && have_feat tls; then # TODO TLS-NET-SERV
		t__net_script t.sh imap -Simap-auth=oauthbearer -Snoimap-use-starttls
		{ imap_hello && printf '\002
T2 AUTHENTICATE XOAUTH2 dXNlcj1zdGVmZmVuAWF1dGg9QmVhcmVyIFN3YXkBAQ==
' &&
			imap_logged_in; } | ../net-test t.sh > "$MBOX" 2>$E0
		cke0 2 0 "$MBOX" '4233548649 160'
	else
		t_echoskip '2:[false/TODO/!TLS]'
	fi

	if have_feat tls-md5; then
		t__net_script t.sh imap -Simap-auth=cram-md5 -Snoimap-use-starttls
		{ imap_hello && printf '\001
T2 AUTHENTICATE CRAM-MD5
\002
+ PDAzMjYxNTc5NDU2Mzc3MTAuMTU2NzI5NDU0MUBhcmNoLTIwMTk+
\001
c3RlZmZlbiA1MTdlZDhlNDhkMDhhN2FkNDUwZDdlNzljYWFhMzNmZQ==
' &&
			imap_logged_in; } | ../net-test t.sh > "$MBOX" 2>$E0
		cke0 3 0 "$MBOX" '4233548649 160'
	else
		t_echoskip '3:[!TLS-MD5]'
	fi

	t_epilog "$@"
} #}}}

t_net_smtp() { #{{{ TODO v15: drop smtp-hostname tests
	t_prolog "$@"

	if [ -n "$TESTS_NET_TEST" ] && have_feat smtp; then :; else
		t_echoskip '[!NET_TEST or !SMTP]'
		t_epilog "$@"
		return
	fi

	t__tls_certs

	helo= mail_from= from= msgid= head_tail=

	have_feat tls && ext_tls=250-STARTTLS || ext_tls=

	# SMTP net-test script {{{
	postmaster_test=ex@am.ple
	smtp__script() {
		file=$1
		proto=$2
		shift 2

		$cat <<-_EOT > ./t.sh
		#!$SHELL -
		<"$file" LC_ALL=C $MAILX $ARGS -Sstealthmua=noagent \\
			-S tls-ca-no-defaults -S tls-ca-file=./ca.pem \\
			-Suser=steffen -Spassword=Sway -s ub \\
			-S 'mta=$proto://localhost:'\$1 \\
			$@ "$postmaster_test"
		_EOT
		$chmod 0755 ./t.sh
	}

	smtp_script_file() {
		file=$1
		shift
		helo=reproducible_build
		mail_from=reproducible_build@$helo
		from=$mail_from
		msgid='
Message-ID: <19961002015007.AQAAAgAA@reproducible_build%reproducible_build>'
		smtp__script "$file" "$@"
	}

	smtp_script() {
		smtp_script_file /dev/null "$@"
	}

	smtp_script_hostname() {
		helo=am.ple
		mail_from=reproducible_build@$helo
		from=$mail_from
		msgid='
Message-ID: <19961002015007.AQAAAgAA@reproducible_build%am.ple>'
		smtp__script /dev/null "$@" -Shostname=am.ple
	}

	smtp_script_hostname_smtp_hostname() {
		helo=am.ple
		mail_from=steffen@am2.ple2
		from=reproducible_build@$helo
		msgid='
Message-ID: <19961002015007.AQAAAgAA@steffen%am2.ple2>'
		smtp__script /dev/null "$@" -Shostname=am.ple -Ssmtp-hostname=am2.ple2
	}

	smtp_script_hostname_smtp_hostname_empty() {
		helo=am.ple
		mail_from=steffen@am.ple
		from=reproducible_build@$helo
		msgid='
Message-ID: <19961002015007.AQAAAgAA@steffen%am.ple>'
		smtp__script /dev/null "$@" -Shostname=am.ple -Ssmtp-hostname=
	}

	smtp_script_from() {
		helo=reproducible_build
		mail_from=steffen.ex@am.ple
		from=$mail_from
		msgid='
Message-ID: <19961002015007.AQAAAgAA@steffen.ex%am.ple>'
		smtp__script /dev/null "$@" -Sfrom=${from}
	}

	smtp_script_from_hostname() {
		helo=am2.ple2
		mail_from=steffen.ex@am.ple
		from=$mail_from
		msgid='
Message-ID: <19961002015007.AQAAAgAA@steffen.ex%am.ple>'
		smtp__script /dev/null "$@" -Sfrom=$mail_from -Shostname=am2.ple2
	}

	smtp_script_from_hostname_smtp_hostname() {
		helo=am2.ple2
		mail_from=steffen@am3.ple3
		from=steffen.ex@am.ple
		msgid='
Message-ID: <19961002015007.AQAAAgAA@steffen%am3.ple3>'
		smtp__script /dev/null "$@" -Sfrom=$from -Shostname=am2.ple2 -Ssmtp-hostname=am3.ple3
	}

	smtp_script_from_hostname_smtp_hostname_empty() {
		helo=am2.ple2
		mail_from=steffen@am2.ple2
		from=steffen.ex@am.ple
		msgid='
Message-ID: <19961002015007.AQAAAgAA@steffen%am2.ple2>'
		smtp__script /dev/null "$@" -Sfrom=$from -Shostname=am2.ple2 -Ssmtp-hostname=
	}

	smtp_script_from_hostname_smtp_from() {
		helo=am.ple
		mail_from=steffen2@am2.ple2
		from=steffen.ex@am.ple
		msgid='
Message-ID: <19961002015007.AQAAAgAA@steffen.ex%am.ple>'
		smtp__script /dev/null "$@" -Shostname=am.ple -Sfrom=$from -Ssmtp-from=steffen2@am2.ple2
	}
	#}}}

	# HE-EH-LOs {{{
	smtp_helo() {
		printf '\002
220 arch-2019 ESMTP Postfix
\001
HELO %s
\002
250 arch-2019, hi dude
' \
		"$helo"
	}

	smtp_ehlo() {
		[ $# -eq 0 ] && printf '\002\n220 arch-2019 ESMTP Postfix\n'
		printf '\001
EHLO %s
\002
250-arch-2019, hi dude
250-AUTH PLAIN LOGIN CRAM-MD5 XOAUTH2 OAUTHBEARER EXTERNAL
250-ENHANCEDSTATUSCODES
' \
		"$helo"
		[ $# -eq 0 ] && [ -n "$ext_tls" ] && printf '%s\n' "$ext_tls"
		printf '250-8BITMIME\n250 PIPELINING\n'
	}
	#}}}

	smtp_auth_ok() { printf '\002\n235 2.7.0 Authentication successful\n'; }

	# After AUTH {{{
	smtp_mail_from_to() {
		printf '\001\nMAIL FROM:<%s>\n\002\n250 2.1.0 Ok\n' "$mail_from"
		printf '\001\nRCPT TO:<%s>\n\002\n250 2.1.5 Ok\n' "$@"
		printf '\001\nDATA\n'
	}

	mail_from_8bitmime=
	smtp_mail_from_to_pipelining() {
		__mftp__=
		[ -n "$mail_from_8bitmime" ] && __mftp__=' BODY='$mail_from_8bitmime
		printf '\001\nMAIL FROM:<%s>%s\n' "$mail_from" "$__mftp__"
		printf 'RCPT TO:<%s>\n' "$@"
		printf 'DATA\n'
	}

	smtp_data() {
		printf '\002\n'
		if [ $# -gt 0 ]; then
			printf '250 2.1.0 Ok\n'
			while [ $# -gt 0 ]; do
				printf '250 2.1.0 Ok\n'
				shift
			done
		fi
		printf '354 End data with <CR><LF>.<CR><LF>\n\001\n'
		smtp_date_from
	}

	smtp_date_from() {
		printf 'Date: Wed, 02 Oct 1996 01:50:07 +0000\nAuthor: %s\nFrom: %s\n' "$from" "$from"
	}

	smtp_to() { printf 'To: ex@am.ple\n'; }

	smtp_head_tail() { printf 'Subject: ub%s%s\n\n' "$msgid" "$head_tail"; }

	smtp_head_all() {
		smtp_mail_from_to ex@am.ple &&
		smtp_data && smtp_to && smtp_head_tail
	}

	smtp_quit() {
		printf '.
\002
250 2.0.0 Ok: queued as 78FFC20305
\001
QUIT
\002
221 2.0.0 Bye
'
	}

	smtp_quit_pipelining() {
		printf '.
QUIT
\002
250 2.0.0 Ok: queued as 78FFC20305
221 2.0.0 Bye
'
	}

	smtp_go() { smtp_head_all && smtp_quit; }
	#}}}

	# Check the *from* / *hostname* / *smtp-from* .. interaction {{{
	smtp_script smtp -Ssmtp-config=-ehlo
	{ smtp_helo && smtp_go; } | ../net-test t.sh > ./t1 2>$E0
	ck0e0 1 0 ./t1

	smtp_script_hostname smtp -Ssmtp-config=-ehlo
	{ smtp_helo && smtp_go; } | ../net-test t.sh > ./t2 2>$E0
	ck0e0 2 0 ./t2

	smtp_script_hostname_smtp_hostname smtp -Ssmtp-config=-ehlo
	{ smtp_helo && smtp_go; } | ../net-test t.sh > ./t3 2>$E0
	ck0e0 3 0 ./t3

	smtp_script_hostname_smtp_hostname_empty smtp -Ssmtp-config=-ehlo
	{ smtp_helo && smtp_go; } | ../net-test t.sh > ./t4 2>$E0
	ck0e0 4 0 ./t4

	smtp_script_from smtp -Ssmtp-config=-ehlo
	{ smtp_helo && smtp_go; } | ../net-test t.sh > ./t5 2>$E0
	ck0e0 5 0 ./t5

	smtp_script_from_hostname smtp -Ssmtp-config=-ehlo
	{ smtp_helo && smtp_go; } | ../net-test t.sh > ./t6 2>$E0
	ck0e0 6 0 ./t6

	smtp_script_from_hostname_smtp_hostname smtp -Ssmtp-config=-ehlo
	{ smtp_helo && smtp_go; } | ../net-test t.sh > ./t7 2>$E0
	ck0e0 7 0 ./t7

	smtp_script_from_hostname_smtp_hostname_empty smtp -Ssmtp-config=-ehlo
	{ smtp_helo && smtp_go; } | ../net-test t.sh > ./t8 2>$E0
	ck0e0 8 0 ./t8

	smtp_script_from_hostname_smtp_from smtp -Ssmtp-config=-ehlo
	{ smtp_helo && smtp_go; } | ../net-test t.sh > ./t9 2>$E0
	ck0e0 9 0 ./t9
	#}}}

	# Real EHLO authentication types {{{
	smtp_script smtp -Ssmtp-config=-all,,plain,, #,ehlo<-implied,plain
	{ smtp_ehlo && printf '\001
AUTH PLAIN AHN0ZWZmZW4AU3dheQ==
' &&
		smtp_auth_ok && smtp_go; } | ../net-test t.sh > ./tauth-1 2>$E0
	ck0e0 auth-1 0 ./tauth-1

	smtp_script smtp -Ssmtp-config=-all,ehlo,login
	{ smtp_ehlo && printf '\001
AUTH LOGIN
\002
334 VXNlcm5hbWU6
\001
c3RlZmZlbg==
\002
334 UGFzc3dvcmQ6
\001
U3dheQ==
' &&
		smtp_auth_ok && smtp_go; } | ../net-test t.sh > ./tauth-2 2>$E0
	ck0e0 auth-2 0 ./tauth-2

	if have_feat tls; then
		smtp_script smtps -Ssmtp-config=-all,ehlo,xoauth2
		{ smtp_ehlo && printf '\001
AUTH XOAUTH2 dXNlcj1zdGVmZmVuAWF1dGg9QmVhcmVyIFN3YXkBAQ==
' &&
			smtp_auth_ok && smtp_go; } | ../net-test -S t.sh > ./tauth-3 2>$E0
		ck0e0 auth-3 0 ./tauth-3
	else
		t_echoskip 'auth-3:[!TLS]'
	fi

	if have_feat tls-md5; then
		smtp_script smtp -Ssmtp-config=-all,ehlo,,cram-md5
		{ smtp_ehlo && printf '\001
AUTH CRAM-MD5
\002
334 PDM2MzI5MzIyMDE2MDM5NDUuMTU2NzQ1NTkxOUBhcmNoLTIwMTk+
\001
c3RlZmZlbiAwZjJmNmViMzI2YmE5M2UxM2YyM2M5MjhjZDYzMTQxOQ==
' &&
			smtp_auth_ok && smtp_go; } | ../net-test t.sh > ./tauth-4 2>$E0
		ck0e0 auth-4 0 ./tauth-4
	else
		t_echoskip 'auth-4:[!TLS-MD5]'
	fi

	# STARTTLS, and more TLS AUTH things
	smtp_script smtp -Ssmtp-config=-all,xoauth2
	{ smtp_ehlo && printf '\001\nNOT REACHED\n'; } | ../net-test -s t.sh > ./tauth-5 2>$EX
	ck0 auth-5 8 ./tauth-5 '3338365820 164'

	if have_feat tls; then
		smtp_script smtp -Ssmtp-config=-all,starttls,xoauth2
		{ smtp_ehlo && printf '\001
STARTTLS
\003
220 2.0.0 Ready to start TLS
' &&
			smtp_ehlo 0 && printf '\001
AUTH XOAUTH2 dXNlcj1zdGVmZmVuAWF1dGg9QmVhcmVyIFN3YXkBAQ==
' &&
			smtp_auth_ok && smtp_go; } | ../net-test -s t.sh > ./tauth-6 2>$E0
		ck0e0 auth-6 0 ./tauth-6

		smtp_script smtp -Ssmtp-config=-all,starttls,externanon \
			-Stls-config-pairs=Certificate=client-pair.pem
		{ smtp_ehlo && printf '\001
STARTTLS
\003
220 2.0.0 Ready to start TLS
' &&
			smtp_ehlo 0 && printf '\001
AUTH EXTERNAL =
' &&
			smtp_auth_ok && smtp_go; } | ../net-test -U -s t.sh > ./tauth-7 2>$E0
		ck0e0 auth-7 0 ./tauth-7

		smtp_script smtps -Ssmtp-config=-all,external \
			-Stls-config-pairs=Certificate=client-pair.pem
		{ smtp_ehlo && printf '\001
AUTH EXTERNAL c3RlZmZlbg==
' &&
			smtp_auth_ok && smtp_go; } | ../net-test -U -S t.sh > ./tauth-8 2>$E0
		ck0e0 auth-8 0 ./tauth-8

		smtp_script smtps -Ssmtp-config=-all,oauthbearer
		{ smtp_ehlo && printf '\001
AUTH OAUTHBEARER bixhPXN0ZWZmZW4sAWhvc3Q9bG9jYWxob3N0AXBvcnQ9NTAwMDABYXV0aD1CZWFyZXIgU3dheQEB
' &&
			smtp_auth_ok && smtp_go; } | ../net-test -S t.sh > ./tauth-9 2>$E0
		ck0e0 auth-9 0 ./tauth-9
	else
		t_echoskip 'auth-{6-9}:[!TLS]'
	fi
	#}}}

	# Some data feeding {{{
	# body data
	$awk '
		BEGIN{
			for(lnlen = i = 0; i < 9999; ++i){
				j = "[" i "]"
				printf j
				if((lnlen += length(j)) >= 70){
					printf "\n"
					lnlen = 0
				}
			}
			if(lnlen > 0)
				printf "\n"
		}' > ./t.dat

	smtp_script_file ./t.dat smtp -Ssmtp-config=-all &&
	{ smtp_helo && smtp_head_all && ${cat} ./t.dat && smtp_quit; } |
		../net-test t.sh > ./tdata-1 2>$E0
	ck0e0 data-1 0 ./tdata-1

	# more RCPT TO:<>
	rcpt_to=$($awk '
			BEGIN{
				for(i = 0; i < 100; i += 2)
					printf "ex-" i "@am.ple "
				printf "ex@am.ple "
				for(i = 1; i < 100; i += 2)
					printf "ex-" i "@am.ple "
			}')
	tolist=$($awk '
			BEGIN{
				for(i = 0; i < 100; i += 2)
					printf "ex-%s@am.ple ", i
			}')
	cclist=$($awk '
			BEGIN{
				for(i = 1; i < 100; i += 2)
					printf "-c ex-%s@am.ple ", i
			}')

	smtp_rcpt_to() {
		__srt_file__=$7 __srt_xfile__=:
		if [ -z "$__srt_file__" ]; then
			__srt_file__=/dev/null
		else
			__srt_xfile__="$cat \"$__srt_file__\""
		fi
		smtp_script_file "$__srt_file__" smtp -Ssmtp-config="$1" $8 $cclist $tolist &&
		{ $2 && $3 $rcpt_to &&
				eval "smtp_data $4" && $awk '
					function doit(i, j){
						printf j
						lnlen = length(j)
						for(; i <= 100; i += 2){
							if(i + 2 > 100){
								printf "ex%s@am.ple\n", (i == 100 ? "" : "-99")
								break
							}

							j = "ex-" i "@am.ple,"
							if((lnlen += length(j)) >= 60){
								lnlen = 1;
								j = j "\n "
							}else
								j = j " "
							printf j
						}
					}
					BEGIN{
						doit(0, "To: ")
						doit(1, "Cc: ")
					}' &&
				smtp_head_tail && eval $__srt_xfile__ && $5; } |
			../net-test t.sh > ./$6 2>$E0
	}

	smtp_rcpt_to -ehlo \
		smtp_helo \
		smtp_mail_from_to '' \
		smtp_quit \
		tdata-2
	ck0e0 data-2 0 ./tdata-2

	mail_from_8bitmime=7BIT
	smtp_rcpt_to all,-starttls,-allmechs \
		smtp_ehlo \
		smtp_mail_from_to_pipelining "$rcpt_to" \
		smtp_quit_pipelining \
		tdata-3
	mail_from_8bitmime=
	ck0e0 data-3 0 ./tdata-3

	if have_feat iconv; then
		echo Pr�sterchen > ./tdata-4.in
		mail_from_8bitmime=8BITMIME
		head_tail='
MIME-Version: 1.0
Content-Type: text/plain; charset="iso-8859-1"
Content-Transfer-Encoding: 8bit'
		smtp_rcpt_to all,-starttls,-allmechs \
			smtp_ehlo \
			smtp_mail_from_to_pipelining "$rcpt_to" \
			smtp_quit_pipelining \
			tdata-4 tdata-4.in \
			'-Smime-encoding=8bit -S ttycharset=LATIN1 -S charset-8bit=LATIN1'
		mail_from_8bitmime= head_tail=
		ck0e0 data-4 0 ./tdata-4
	else
		t_echoskip '4:[!ICONV]'
	fi
	#}}}

	# RFC 5321, 2.3.5: allow plain "postmaster"
	postmaster_test='<PoStMASTER>'
	mail_from=i@a from='ch <i@a>'
	msgid='
Message-ID: <19961002015007.AQAAAgAA@i%a>'
	smtp__script /dev/null smtp -Ssmtp-config=-ehlo -Shostname= -Sfrom="'$from'" -Sfullnames
	{ smtp_helo && smtp_mail_from_to postmaster && smtp_data &&
			printf 'To: <PoStMASTER>\n' &&
			smtp_head_tail && smtp_quit; } |
		../net-test t.sh > ./tpostmaster 2>$E0
	ck0e0 postmaster 0 ./tpostmaster

	t_epilog "$@"
} #}}}
#}}}

# Test support {{{
# Message generation and other header/message content {{{
gm() { t__gm y '' "$@"; }
gmX() { t__gm y 1 "$@"; }
gmx() { t__gm y 2 "$@"; }
gpm() { t__gm '' '' "$@"; }
gpmX() { t__gm '' 1 "$@"; }
gpmx() { t__gm '' 2 "$@"; }

t__gm() {
	xbound=$1
	ismime=$2
	shift 2

	th() {
		printf '%s: ' $1
		case "$3" in
		[0-9]*)
			___hi=1
			while [ $___hi -le $3 ]; do
				[ $___hi -gt 1 ] && printf ', '
				printf '%s%s <%s%s@exam.ple>' $1 $___hi $2 $___hi
				___hi=$(add $___hi 1)
			done
			;;
		*)
			printf '%s' "$3"
			;;
		esac
		printf '\n'
	}

	ref_chain() {
		ref=
		while [ $# -gt 0 ]; do
			[ -n "$ref" ] && ref="$ref "
			ref="$ref<$1>"
			shift
		done
		th References ref "$ref"
	}

	printf 'From reproducible_build Wed Oct  2 01:50:07 1996\n'
	# date first (too rare, too lazy)
	date='Wed, 02 Oct 1996 01:50:07 +0000'
	if [ "$1" = date ]; then
		date=$2
		shift 2
	fi
	printf 'Date: %s\n' "$date"

	body=Body
	mid=
	if [ -n "$JOB_MSG_ID" ]; then
		mid=-$JOB_MSG_ID
	else
		JOB_MSG_ID=0
	fi
	JOB_MSG_ID=$(add $JOB_MSG_ID 1)
	mid='20200204225307.FaKeD%bo@oo'$mid

	while [ $# -ge 2 ]; do
		case "$1" in
		fr*) th From from "$2";;
		to) th To to "$2";;
		cc) th Cc cc "$2";;
		bcc) th Bcc bcc "$2";;
		su*) printf 'Subject: %s\n' "$2";;
		bo*) body=$2;;
		mid) mid=$2;;
		irt) th In-Reply-To irt "<$2>";;
		ref) ref_chain $2;;
		date) echo >&2 'ERROR: gm(): date NOT FIRST';;
		*) th $1 $1 "$2";;
		esac
		shift 2
	done

	if [ -z "$ismime" ]; then
		printf '\n%s\n\n' "$body"
	else
		xbound1= xbound2= xbound3= xbound4=
		[ -n "$xbound" ] && xbound1='	 	' xbound2=' 	 ' xbound3=' ' xbound4='	'
		printf 'MIME-Version: 1.0
Message-ID: <%s>
Content-Type: multipart/mixed; boundary="=BOUNDOUT="

--=BOUNDOUT=%s
Content-Type: multipart/alternative; boundary==BOUNDIN=

--=BOUNDIN=%s
Content-Type: text/plain; charset=utf-8
Content-Transfer-Encoding: 8-bit

%s

--=BOUNDIN=%s
Content-Type: text/html; charset=utf-8
Content-Transfer-Encoding: 8-bit

<HTML><BODY>%s<BR></BODY></HTML>

--=BOUNDIN=--%s
' "$mid" "$xbound1" "$xbound2" "$body" "$xbound4" "$body" "$xbound3"

		if [ "$ismime" != 2 ]; then
			printf '
--=BOUNDOUT=
Content-Type: text/troff

Golden Brown

--=BOUNDOUT=%s
Content-Type: text/x-uuencode

Aprendimos a quererte
' "$xbound3"

		fi
		printf '%s=BOUNDOUT=--%s\n\n' '--' "$xbound4"
	fi
}

t__x1_msg() {
	${cat} <<-_EOT
	From neverneverland  Sun Jul 23 13:46:25 2017
	Subject: Bugstop: five miles out 1
	Reply-To: mister originator1 <mr1@originator>
	From: mister originator1 <mr1@originator>
	To: bugstop-commit@five.miles.out
	Cc: is1@a.list
	In-reply-to: <20170719111113.bkcMz%laber1@backe.eu>
	Date: Wed, 19 Jul 2017 09:22:57 -0400
	Message-Id: <20170719132257.766AF781267-1@originator>
	Mail-Followup-To: bugstop@five.miles.out, laber@backe.eu, is@a.list
	Status: RO
	
	That's appalling, I.
	
	_EOT
}

t__x2_msg() {
	${cat} <<-_EOT
	From neverneverland  Sun Jul 23 13:47:25 2017
	Subject: Bugstop: five miles out 2
	Reply-To: mister originator2 <mr2@originator>
	From: mister originator2 <mr2@originator>
	To: bugstop-commit@five.miles.out
	Cc: is2@a.list
	In-reply-to: <20170719111113.bkcMz%laber2@backe.eu>
	Date: Wed, 19 Jul 2017 09:23:57 -0400
	Message-Id: <20170719132257.766AF781267-2@originator>
	Status: RO
	
	That's appalling, II.
	
	_EOT
}

t__x3_msg() {
	${cat} <<-_EOT
	From neverneverland  Sun Jul 23 13:48:25 2017
	Subject: Bugstop: five miles out 3
	Reply-To: mister originator3 <mr3@originator>
	From: mister originator3 <mr3@originator>
	To: bugstop-commit@five.miles.out
	Cc: is3@a.list
	In-reply-to: <20170719111113.bkcMz%laber3@backe.eu>
	Date: Wed, 19 Jul 2017 09:24:57 -0400
	Message-Id: <20170719132257.766AF781267-3@originator>
	Status: RO
	
	That's appalling, III.
	
	_EOT
}

t__put_subject() {
	# MIME encoding (QP) stress message subject
	printf 'Äbrä  Kä?dä=brö 	 Fü?di=bus? '\
'adadaddsssssssddddddddddddddddddddd'\
'ddddddddddddddddddddddddddddddddddd'\
'ddddddddddddddddddddddddddddddddddd'\
'dddddddddddddddddddd Hallelulja? Od'\
'er?? eeeeeeeeeeeeeeeeeeeeeeeeeeeeee'\
'eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee'\
'eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee f'\
'fffffffffffffffffffffffffffffffffff'\
'fffffffffffffffffffff ggggggggggggg'\
'ggggggggggggggggggggggggggggggggggg'\
'ggggggggggggggggggggggggggggggggggg'\
'ggggggggggggggggggggggggggggggggggg'\
'gggggggggggggggg'
}

t__put_body() {
	# MIME encoding (QP) stress message body
	printf \
'Ich bin eine DÖS-Datäi mit sehr langen Zeilen und auch '\
'sonst bin ich ganz schön am Schleudern, da kannste denke '\
"wasde willst, gelle, gelle, gelle, gelle, gelle.\r\n"\
"Ich bin eine DÖS-Datäi mit langen Zeilen und auch sonst \r\n"\
"Ich bin eine DÖS-Datäi mit langen Zeilen und auch sonst 1\r\n"\
"Ich bin eine DÖS-Datäi mit langen Zeilen und auch sonst 12\r\n"\
"Ich bin eine DÖS-Datäi mit langen Zeilen und auch sonst 123\r\n"\
"Ich bin eine DÖS-Datäi mit langen Zeilen und auch sonst 1234\r\n"\
"Ich bin eine DÖS-Datäi mit langen Zeilen und auch sonst 12345\r\n"\
"Ich bin eine DÖS-Datäi mit langen Zeilen und auch sonst 123456\r\n"\
"Ich bin eine DÖS-Datäi mit langen Zeilen und auch sonst 1234567\r\n"\
"Ich bin eine DÖS-Datäi mit langen Zeilen und auch sonst 12345678\r\n"\
"Ich bin eine DÖS-Datäi mit langen Zeilen und auch sonst 123456789\r\n"\
"Unn ausserdem habe ich trailing SP/HT/SP/HT whitespace 	 	\r\n"\
"Unn ausserdem habe ich trailing HT/SP/HT/SP whitespace	 	 \r\n"\
"auf den zeilen vorher.\r\n"\
"From am Zeilenbeginn und From der Mitte gibt es auch.\r\n"\
".\r\n"\
"Die letzte Zeile war nur ein Punkt.\r\n"\
"..\r\n"\
"Das waren deren zwei.\r\n"\
" \r\n"\
"Die letzte Zeile war ein Leerschritt.\n"\
"=VIER = EQUAL SIGNS=ON A LINE=\r\n"\
"Prösterchen.\r\n"\
".\n"\
"Die letzte Zeile war nur ein Punkt, mit Unix Zeilenende.\n"\
"..\n"\
"Das waren deren zwei.  ditto.\n"\
"Prösterchen.\n"\
"Unn ausseerdem habe ich trailing SP/HT/SP/HT whitespace 	 	\n"\
"Unn ausseerdem habe ich trailing HT/SP/HT/SP whitespace	 	 \n"\
"auf den zeilen vorher.\n"\
"ditto.\n"\
"Ich bin eine ziemlich lange, steile, scharfe Zeile mit Unix Zeilenende.\n"\
"Ich bin eine ziemlich lange, steile, scharfe Zeile mit Unix Zeilenende.1"\
"\n"\
"Ich bin eine ziemlich lange, steile, scharfe Zeile mit Unix Zeilenende.12"\
"\n"\
"Ich bin eine ziemlich lange, steile, scharfe Zeile mit Unix Zeilenende.12"\
"3\n"\
"Ich bin eine ziemlich lange, steile, scharfe Zeile mit Unix Zeilenende.12"\
"34\n"\
"Ich bin eine ziemlich lange, steile, scharfe Zeile mit Unix Zeilenende.12"\
"345\n"\
"Ich bin eine ziemlich lange, steile, scharfe Zeile mit Unix Zeilenende.12"\
"3456\n"\
"QP am Zeilenende über soft-nl hinweg\n"\
"Ich bin eine ziemlich lange, steile, scharfe Zeile mit Unix Zeilenende."\
"ö123\n"\
"Ich bin eine ziemlich lange, steile, scharfe Zeile mit Unix Zeilenende."\
"1ö23\n"\
"Ich bin eine ziemlich lange, steile, scharfe Zeile mit Unix Zeilenende."\
"12ö3\n"\
"Ich bin eine ziemlich lange, steile, scharfe Zeile mit Unix Zeilenende."\
"123ö\n"\
"=VIER = EQUAL SIGNS=ON A LINE=\n"\
" \n"\
"Die letzte Zeile war ein Leerschritt.\n"\
' '
}
#}}}

t__scope_monster() { #{{{ $NTICK[if set `eval'ed after setup!], $SCOPE[=],$CALL1[=call],$CALL2[=xcall]
	${cat} << '__EOT'
\i -Z SCOPE; \se SCOPE; \en
\i -Z CALL1; \se CALL1=call; \en
\i -Z CALL2; \se CALL2=xcall; \en
\define bla {
	\ec "bla: $i y<$y> DEAD<$DEAD> crt<$crt>"
}
\define v {
	\ec "in v: $i, y<$y> DEAD<$DEAD> crt<$crt>"
	\i $((i++)) -gt 3
		\i $i -eq 5
			\eval "$CALL1" x
		\el
			\eval "$SCOPE" "$CALL1" x
		\en
		\ec "out v: $i, y<$y> DEAD<$DEAD> crt<$crt>"
	\en
}
\define x {
	\eval "$SCOPE" se DEAD=d\$i y=y\$i
	\ec "x i=$i y=$y DEAD=$DEAD crt=$crt"
	\i $i -gt 6
		\eval "$CALL2" y
	\el
		\eval "$CALL1" y
	\en
}
\define y {
	\se crt=$i
	\ec "y i=$i y=$y DEAD=$DEAD crt=$crt"
	\eval "$SCOPE" "$CALL2" z
}
\define z {
	\eval local pp se crt=$((i + 10))
	\ec "z i=$i y=$y DEAD=$DEAD crt=$crt"
}
\ec "0: SCOPE=$SCOPE CALL1=$CALL1 CALL2=$CALL2"; \se i=1
\ec 1
\i -Z NTICK; \call v; \el; eval "$NTICK"; \en
\ec 2
\i -Z NTICK; \call v; \en
\ec 3
\i -Z NTICK; \call v; \en
\ec call bla
\i -Z NTICK; \call v; \en
\call bla
\i -Z NTICK; \call v; \en
\ec "4 y=$y DEAD=$DEAD crt=$crt"
\i -Z NTICK; \call v; \en
\ec "bye: i=$i y=$y DEAD=$DEAD crt=$crt"
\i -Z NTICK; \call v; \en
\xit
__EOT
} #}}}

t__net_script() {
	file=$1 proto=$2
	shift 2

	t__tls_certs

	$cat <<_EOT > $file
#!$SHELL -
</dev/null $MAILX -# $ARGS \\
	-S tls-ca-no-defaults -S tls-ca-file=./ca.pem -Suser=steffen -Spassword=Sway $@ \\
	-Y 'File $proto://localhost:'\$1 -Y 'h;q'
_EOT
	$chmod 0755 $file
}

# TLS keys and certificates {{{
t__tls_certs() {
	if have_feat tls; then :; else
		return 1
	fi

	__tls_certs_harderr=
	while :; do
		[ -d ../t.tls.db ] && {
			t__tls__copy
			return ${?}
		}
		[ -n "${__tls_cert_harderr}" ] && return 1
		if ${mkdir} ../t.tls.db 2>/dev/null; then
			t__tls__create 2>>${E} 1>&2 || {
				e=${?}
				${rm} -rf ../t.tls.db
				return ${e}
			}
		else
			__tls_certs_harderr=1
		fi
	done
}

t__tls__create() ( #{{{
	cd ../t.tls.db
	echo >&2 '[>>> Test SSL/TLS keys/certificates setup]'

	${cat} <<_EOT > ./t-root-ca.cnf
extensions = ext_v3_ca
[req]
x509_extensions = ext_v3_ca
distinguished_name = req_distinguished_name
attributes = req_attributes
prompt = no
[req_distinguished_name]
C = IT
ST = ROOT-CA-ST
L = ROOT-CA-L
O = ROOT-CA-O
OU = ROOT-CA-OU
CN = ROOT-CA-CN
emailAddress = test@root-ca.example
# At one time AlpineLinux OpenSSL required that:
[req_attributes]
challengePassword = hi ca it is me me me
# Extensions for a typical CA
[ext_v3_ca]
# PKIX recommendation
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid:always,issuer
basicConstraints = critical,CA:true
_EOT

	${cat} <<_EOT > ./t-root2-ca.cnf
extensions = ext_v3_ca
[req]
x509_extensions = ext_v3_ca
distinguished_name = req_distinguished_name
attributes = req_attributes
prompt = no
[req_distinguished_name]
C = IT
ST = ROOT2-CA-ST
L = ROOT2-CA-L
O = ROOT2-CA-O
OU = ROOT2-CA-OU
CN = ROOT2-CA-CN
emailAddress = test@root2-ca.example
[req_attributes]
challengePassword = hi ca it is me me me
# Extensions for a typical CA
[ext_v3_ca]
# PKIX recommendation
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid:always,issuer
basicConstraints = critical,CA:true
_EOT

	${cat} <<_EOT > ./t-ca.cnf
extensions = ext_v3_ca
[req]
x509_extensions = ext_v3_ca
distinguished_name = req_distinguished_name
attributes = req_attributes
prompt = no
[req_distinguished_name]
C = IT
ST = CA-ST
L = CA-L
O = CA-O
OU = CA-OU
CN = CA-CN
emailAddress = test@ca.example
[req_attributes]
challengePassword = hi ca it is me me me
# Extensions for a typical CA
[ext_v3_ca]
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid:always,issuer
basicConstraints = critical,CA:true
_EOT

	${cat} <<_EOT > ./t-srv.cnf
extensions = ext_srv_cert
[req]
x509_extensions = ext_srv_cert
distinguished_name = req_distinguished_name
attributes = req_attributes
prompt = no
[req_distinguished_name]
C = IT
ST = SERV-ST
L = SERV-L
O = SERV-O
OU = SERV-OU
CN = localhost
emailAddress = test@srv.example
[req_attributes]
challengePassword = hi ca it is me me me
[ext_srv_cert]
basicConstraints = CA:FALSE
extendedKeyUsage = critical,serverAuth,emailProtection
subjectAltName = DNS:localhost
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid,issuer
_EOT

	${cat} <<_EOT > ./t.cnf
extensions = ext_usr_cert
[req]
x509_extensions = ext_usr_cert
distinguished_name = req_distinguished_name
attributes = req_attributes
prompt = no
[req_distinguished_name]
C = IT
ST = Over the
L = rainbow
O = S-mailx
OU = S-mailx.tls
CN = S-mailx.test3
emailAddress = test@localhost
[req_attributes]
challengePassword = hi ca it is me me me
[ext_usr_cert]
basicConstraints = CA:FALSE
extendedKeyUsage = critical,clientAuth,emailProtection
subjectKeyIdentifier = hash
_EOT

	${cat} <<_EOT > ./t2.cnf
extensions = ext_usr_cert
[req]
x509_extensions = ext_usr_cert
distinguished_name = req_distinguished_name
attributes = req_attributes
prompt = no
[req_distinguished_name]
C = IT
ST = Over the
L = rainbow
O = S-mailx2
OU = S-mailx2.tls
CN = S-mailx2.test3
emailAddress = test2@localhost
[req_attributes]
challengePassword = hi ca it is me me me
[ext_usr_cert]
basicConstraints = CA:FALSE
extendedKeyUsage = critical,clientAuth,emailProtection
subjectKeyIdentifier = hash
_EOT

	## Root CA
	openssl req -newkey ${OSSL_NEWKEY_SPEC} -config t-root-ca.cnf -nodes \
		-keyout root-ca-key.pem -out root-ca-req.pem || exit 1
	openssl x509 -req -in root-ca-req.pem -extfile t-root-ca.cnf \
		-signkey root-ca-key.pem \
		-out root-ca-cert.pem || exit 2

	## Root CA 2
	openssl req -newkey ${OSSL_NEWKEY_SPEC} -config t-root2-ca.cnf -nodes \
		-keyout root2-ca-key.pem -out root2-ca-req.pem || exit 1
	openssl x509 -req -in root2-ca-req.pem -extfile t-root2-ca.cnf \
		-signkey root2-ca-key.pem \
		-out root2-ca-cert.pem || exit 2

	${cat} root-ca-cert.pem root2-ca-cert.pem > ca.pem

	## Server CA, sign with root CA
	openssl req -newkey ${OSSL_NEWKEY_SPEC} -config t-ca.cnf -nodes \
		-keyout server-ca-key.pem -out server-ca-req.pem || exit 3
	openssl x509 -req -in server-ca-req.pem -extfile t-ca.cnf \
		-CA root-ca-cert.pem -CAkey root-ca-key.pem -CAcreateserial \
		-out server-ca-cert.pem || exit 4

	## Server certificate, sign with server CA
	openssl req -newkey ${OSSL_NEWKEY_SPEC} -config t-srv.cnf -nodes \
		-keyout server-key.pem -out server-req.pem || exit 5
	openssl x509 -req -in server-req.pem -extfile t-srv.cnf \
		-CA server-ca-cert.pem -CAkey server-ca-key.pem -CAcreateserial \
		-out server-cert.pem || exit 6
	${cat} server-cert.pem server-ca-cert.pem > server-chain.pem

	# Same, password protected
	openssl req -newkey ${OSSL_NEWKEY_SPEC} -config t.cnf \
		-passout pass:server-key-pass \
		-keyout server-pass-key.pem -out server-pass-req.pem || exit 7
	openssl x509 -req -in server-pass-req.pem -extfile t.cnf \
		-CA server-ca-cert.pem -CAkey server-ca-key.pem -CAcreateserial \
		-out server-pass-cert.pem || exit 8
	${cat} server-pass-cert.pem server-ca-cert.pem > server-pass-chain.pem

	 ##
	openssl dhparam -check -text -out dh512.pem -5 512 || exit 9

	## Client certificate
	openssl req -newkey ${OSSL_NEWKEY_SPEC} -config t.cnf -nodes \
		-keyout client-key.pem -out client-req.pem || exit 10
	openssl x509 -req -in client-req.pem -extfile t.cnf \
		-CA root-ca-cert.pem -CAkey root-ca-key.pem -CAcreateserial \
		-out client-cert.pem || exit 11
	${cat} client-key.pem client-cert.pem > client-pair.pem
	${cat} client-cert.pem root-ca-cert.pem > client-chain.pem

	# With password
	openssl req -newkey ${OSSL_NEWKEY_SPEC} -config t.cnf \
		-passout pass:client-key-pass \
		-keyout client-pass-key.pem -out client-pass-req.pem || exit 12
	openssl x509 -req -in client-pass-req.pem -extfile t.cnf \
		-passin pass:client-key-pass \
		-CA root-ca-cert.pem -CAkey root-ca-key.pem -CAcreateserial \
		-out client-pass-cert.pem || exit 13
	${cat} client-pass-key.pem client-pass-cert.pem > client-pass-pair.pem
	${cat} client-pass-cert.pem root-ca-cert.pem > client-pass-chain.pem

	## Client 2 certificate
	openssl req -newkey ${OSSL_NEWKEY_SPEC} -config t2.cnf -nodes \
		-keyout client2-key.pem -out client2-req.pem || exit 10
	openssl x509 -req -in client2-req.pem -extfile t2.cnf \
		-CA root2-ca-cert.pem -CAkey root2-ca-key.pem -CAcreateserial \
		-out client2-cert.pem || exit 11
	${cat} client2-key.pem client2-cert.pem > client2-pair.pem
	${cat} client2-cert.pem root2-ca-cert.pem > client2-chain.pem

	echo >&2 '[<<< Test SSL/TLS keys/certificates setup]'
	printf '' > .t_tls_is_setup
) #}}}

t__tls__copy() {
	while :; do
		[ -f ../t.tls.db/.t_tls_is_setup ] && break
		if [ -z "${SUBSECOND_SLEEP}" ]; then
			sleep 1 &
		else
			sleep .25 &
		fi
		wait ${!}
	done
	__cp=${cp}
	[ -n "${ln}" ] && __cp=${ln}
	${__cp} -f ../t.tls.db/*.* .
}
#}}}
#}}}

# Test all configs TODO does not cover all *combinations*, stupid!
cc_all_configs() { #{{{
	if [ ${JOBNO} -gt 1 ]; then
		JOBNO='-j '${JOBNO}
	else
		JOBNO=
	fi

	< ${CONF} ${awk} '
		BEGIN{
			ALWAYS = "OPT_AUTOCC=1 OPT_AMALGAMATION=1"
			NOTME["OPT_AUTOCC_STACKPROT"] = 1
			NOTME["OPT_ALWAYS_UNICODE_LOCALE"] = 1
			NOTME["OPT_CROSS_BUILD"] = 1
			NOTME["OPT_AUTOCC"] = 1
			NOTME["OPT_AMALGAMATION"] = 1
			NOTME["OPT_DEBUG"] = 1
			NOTME["OPT_DEVEL"] = 1
			NOTME["OPT_ASAN_ADDRESS"] = 1
			NOTME["OPT_USAN"] = 1
			NOTME["OPT_EXTERNAL_MEM_CHECK"] = 1

			#OPTVALS
			OPTNO = 0

			MULCHOICE["OPT_ICONV"] = "VAL_ICONV"
				MULVALS["VAL_ICONV"] = 1
			MULCHOICE["OPT_IDNA"] = "VAL_IDNA"
				MULVALS["VAL_IDNA"] = 1

			#VALKEYS[0] = "VAL_RANDOM"
				VALVALS["VAL_RANDOM"] = 1
			VALNO = 0
		}
		/^[	 ]*OPT_/{
			sub(/^[	 ]*/, "")
			# This bails for UnixWare 7.1.4 awk(1), but preceding = with \
			# does not seem to be a compliant escape for =
			#sub(/=.*$/, "")
			$1 = substr($1, 1, index($1, "=") - 1)
			if(!NOTME[$1])
				OPTVALS[OPTNO++] = $1
			next
		}
		/^[	 ]*VAL_/{
			sub(/^[	 ]*/, "")
			val = substr($0, index($0, "=") + 1)
			if(val ~ /^"/){
				val = substr(val, 2)
				val = substr(val, 1, length(val) - 1)
			}
			$1 = substr($1, 1, index($1, "=") - 1)
			if(MULVALS[$1])
				MULVALS[$1] = val
			else if(VALVALS[$1]){
				VALKEYS[VALNO++] = $1
				VALVALS[$1] = val
			}
			next
		}
		function onepass(addons){
			a_onepass__worker(addons, "1", "0")
			a_onepass__worker(addons, "0", "1")
		}
		function a_onepass__worker(addons, b0, b1){
			# Doing this completely sequentially and not doing make distclean in
			# between runs should effectively result in lesser compilations.
			# It is completely dumb nonetheless... TODO
			for(ono = 0; ono < OPTNO; ++ono){
				myconf = mula = ""
				for(i = 0; i < ono; ++i){
					myconf = myconf " " OPTVALS[i] "=" b0 " "
					if(b0 == "1"){
						j = MULCHOICE[OPTVALS[i]]
						if(j){
							if(i + 1 == ono)
								mula = j
							else
								myconf = myconf " " MULCHOICE[OPTVALS[i]] "=any "
						}
					}
				}
				for(i = ono; i < OPTNO; ++i){
					myconf = myconf " " OPTVALS[i] "=" b1 " "
					if(b1 == "1"){
						j = MULCHOICE[OPTVALS[i]]
						if(j){
							if(i + 1 == OPTNO)
								mula = j;
							else
								myconf = myconf " " MULCHOICE[OPTVALS[i]] "=any "
						}
					}
				}

				for(i in VALKEYS)
					myconf = VALKEYS[i] "=any " myconf

				myconf = myconf " " ALWAYS " " addons

				if(mula == "")
					print myconf
				else{
					i = split(MULVALS[mula], ia)
					j = "any"
					while(i >= 1){
						j = ia[i--] " " j
						print mula "=\"" j "\" " myconf
					}
				}
			}
		}
		END{
			print "CONFIG=NULL OPT_AUTOCC=1"
			print "CONFIG=NULLI OPT_AUTOCC=1"
				for(i in VALKEYS){
					j = split(VALVALS[VALKEYS[i]], ia)
					k = "any"
					while(j >= 1){
						k = ia[j--] " " k
						print VALKEYS[i] "=\"" k "\" CONFIG=NULLI OPT_AUTOCC=1"
					}
				}
			print "CONFIG=MINIMAL OPT_AUTOCC=1"
			print "CONFIG=NETSEND OPT_AUTOCC=1"
			print "CONFIG=MAXIMAL OPT_AUTOCC=1"
				for(i in VALKEYS){
					j = split(VALVALS[VALKEYS[i]], ia)
					k = "any"
					while(j >= 1){
						k = ia[j--] " " k
						print VALKEYS[i] "=\"" k "\" CONFIG=MAXIMAL OPT_AUTOCC=1"
					}
				}
			print "CONFIG=DEVEL OPT_AUTOCC=1"
			print "CONFIG=ODEVEL OPT_AUTOCC=1"

			print split_here

			onepass("OPT_DEBUG=1")
			onepass("")
		}
	' | while read c; do
		if [ "$c" = split_here ]; then
			printf 'Predefined configs done, now OPT_ combinations\n'
			printf 'Predefined configs done, now OPT_ combinations\n' >&2
			${SHELL} -c "cd ../ && ${MAKE} distclean"
			continue
		fi
		printf "\n\n##########\n${MAKE} ${JOBNO} config $c\n"
		printf "\n\n##########\n${MAKE} ${JOBNO} config $c\n" >&2
		${SHELL} -c "cd .. && ${MAKE} ${JOBNO} config ${c}"
		if [ $? -eq 69 ]; then
			printf 'Skipping after config, nothing changed\n'
			printf 'Skipping after config, nothing changed\n' >&2
			continue
		fi
		${SHELL} -c "cd ../ && ${MAKE} ${JOBNO} build test"
	done
	cd .. && ${MAKE} distclean
} #}}}

t_all() { #{{{
	# Absolute Basics
	jspawn eval
	jspawn call_xcall
	jspawn X_Y_opt_input_go_stack
	jspawn more_source_go_stack
	jspawn X_errexit
	jspawn Y_errexit
	jspawn S_freeze
	jspawn f_batch_order
	jspawn input_inject_semicolon_seq
	jspawn wysh
	jspawn commandalias # test now, save space later on!
	jspawn posix_compat
	jsync

	# Basics (variables, program logic, arg stuff etc.: all here)
	jspawn shcodec
	jspawn ifelse
	jspawn call_xcall_scope
	jspawn call_ret
	jspawn macro_param_shift
	jspawn localopts # v15-compat
	jspawn environ
	jspawn loptlocenv
	jspawn csop # often used
	jspawn vexpr # often used
	jspawn xcall_heavy
	jspawn local_x_call_environ
	jspawn vpospar
	jspawn atxplode
	jspawn read
	jspawn readsh
	jspawn fop
	jspawn msg_number_list
	jsync

	# Send/RFC absolute basics
	jspawn addrcodec
	jspawn headerpick # (Just so we have a notion it works a bit .. now)
	jspawn can_send_rfc
	jspawn mta_args
	jspawn reply
	jspawn forward
	jspawn resend
	jspawn message_id
	jspawn date_tz
	jsync

	# VFS
	jspawn copy
	jspawn save
	jspawn move
	jspawn mbox
	jspawn maildir
	jspawn eml_and_stdin_pipe
	jspawn write # (not really vfs)
	jspawn pipe # "
	jsync

	# MIME and RFC basics
	jspawn mime_if_not_ascii
	jspawn mime_encoding
	jspawn xxxheads_rfc2047
	jspawn iconv_mbyte_base64
	jspawn iconv_mainbody
	jspawn mime_force_sendout
	jspawn ttycharset_detect
	jspawn binary_mainbody
	jspawn C_opt_customhdr
	jsync

	# Operational basics with trivial tests
	jspawn alias
	jspawn charsetalias
	jspawn shortcut
	jspawn netrc
	jspawn states_and_primary_secondary
	jspawn specifying_sorting
	jsync

	# Operational basics with easy tests
	jspawn expandaddr # (after t_alias)
	jspawn mta_aliases # (after t_expandaddr)
	jspawn filetype
	jspawn e_H_L_opts
	jspawn on_mailbox
	jspawn q_t_etc_opts
	jspawn message_injections
	jspawn quotes
	jspawn attachments
	jspawn rfc2231 # (after attachments)
	jspawn mimetype
	jspawn mime_types_load_control
	jsync

	# Around state machine, after basics
	jspawn alternates
	jspawn cmd_escapes
	jspawn compose_edits
	jspawn digmsg
	jspawn on_main_loop_tick
	jspawn on_program_exit
	jsync

	# Heavy use of/rely on state machine (behavior) and basics
	jspawn compose_hooks
	jspawn mass_recipients
	jspawn lreply_futh_rth_etc
	jspawn pipe_handlers
	jspawn mailcap
	jsync

	# Unclassified rest
	jspawn bang
	jspawn colour
	jspawn headerorder
	jspawn top
	jspawn z
	jsync

	# OPT_TLS (basics, like S/MIME)
	jspawn s_mime
	jsync

	## OPT_NET_TEST -> major switch $TESTS_NET_TEST as below
	jspawn net_pop3
	jspawn net_imap
	jspawn net_smtp
	jsync

	jsync 1
} #}}}

# Running{{{
xsec=y ssec=$SECONDS
if [ -z "$ssec" ]; then
	xsec=
	{ ssec=$(date +%s); } >/dev/null 2>&1 && xsec=date
fi

if [ -z "$CHECK$RUN_TEST" ]; then
	jobs_max
	cc_all_configs
else
	if have_feat debug; then
		if have_feat devel; then
			JOBSYNC=1
			DEVELDIFF=y
			DUMPERR=y
			ARGS="${ARGS} -Smemdebug"
			JOBWAIT=$(add $JOBWAIT $JOBWAIT)
		fi
	elif have_feat devel; then
		DEVELDIFF=y
		DUMPERR=y
		LOOPS_MAX=${LOOPS_BIG}
	fi
	color_init

	if [ "${OPT_USAN}" != 0 ] || [ "${OPT_ASAN_ADDRESS}" != 0 ]; then
		${rm} -f t.SANI
		FILTER_ERR=filter_err_sani
	fi

	if [ -z "${RUN_TEST}" ] || [ ${#} -eq 0 ]; then
		jobs_max
		printf 'Will do up to %s tests in parallel, with a %s second timeout\n' ${JOBNO} ${JOBWAIT}
		jobreaper_start
		t_all
		jobreaper_stop
	else
		JOBNO=1
		printf 'Tests have a %s second timeout\n' ${JOBWAIT}
		jobreaper_start
		while [ ${#} -gt 0 ]; do
			jspawn ${1}
			shift
		done
		jobreaper_stop
	fi

	if [ "${OPT_USAN}" != 0 ] || [ "${OPT_ASAN_ADDRESS}" != 0 ]; then
		echo '... Please find *SANitizer etc in t.SANI'
	fi
fi

if [ -n "$xsec" ]; then
	esec=$SECONDS
	[ $xsec = date ] && esec=$(date +%s)
fi

printf '%u tests: %s%u ok%s, %s%u failure(s)%s.  %s%u test(s) skipped%s\n' \
	"$TESTS_PERFORMED" "$COLOR_OK_ON" "$TESTS_OK" "$COLOR_OK_OFF" \
	"$COLOR_ERR_ON" "$TESTS_FAILED" "$COLOR_ERR_OFF" \
	"$COLOR_WARN_ON" "$TESTS_SKIPPED" "$COLOR_WARN_OFF"
[ -n "$xsec" ] && echo 'Elapsed seconds: '$($awk 'BEGIN{print '"$esec"' - '"$ssec"'}')
#}}}

exit $ESTAT
# s-sht-mode  vim:set fenc=latin1:
