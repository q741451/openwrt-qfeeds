#!/bin/sh

################################ User Section   #################################

################################ Deamon Section #################################
# User Config
DEAMON_NAME=deamon
DEAMON_INSTANCE_NAME=$1
DEAMON_CMD=$2
DEAMON_ENV=$3

# User Config Extra
DEAMON_UMASK=
DEAMON_LIMIT_NOFILE=
DEAMON_FIRST_DELAY=

# Base Config
DEAMON_PID_PATH=/var/run
DEAMON_SERVICE_THRESHOLD=3600
DEAMON_SERVICE_TIMEOUT=10
DEAMON_SERVICE_RETRY=20
DEAMON_DEBUG=

# Parm
DEAMON_PID_NAME=
DEAMON_SERVICE_FAILED_COUNT=0
DEAMON_SERVICE_EXEC_START_TIME=
DEAMON_SERVICE_EXEC_OVER_TIME=
DEAMON_SCRIPT_PID=

# Function
DEAMON_get_time_s()
{
  echo "$(awk -F' ' '{print $1}' /proc/uptime | awk -F'.' '{print $1}')"
}
DEAMON_exec_with_pid()
{
  local PID
  if [ -n "$DEAMON_DEBUG" ]; then
    $1 &
  else
    $1 > /dev/null 2>&1 &
  fi
  PID=$!
  echo $PID > $DEAMON_PID_PATH/$DEAMON_PID_NAME-exec.pid
  wait $PID
  rm -rf $DEAMON_PID_PATH/$DEAMON_PID_NAME-exec.pid
}
DEAMON_parse_env()
{
  local kv IFS=,
  for kv in $DEAMON_ENV; do
    case "$kv" in
      '') ;;
      DEAMON_UMASK=*|DEAMON_LIMIT_NOFILE=*|DEAMON_FIRST_DELAY=*|DEAMON_PID_PATH=*|\
      DEAMON_SERVICE_THRESHOLD=*|DEAMON_SERVICE_TIMEOUT=*|DEAMON_SERVICE_RETRY=*|DEAMON_DEBUG=*)
        eval "${kv%%=*}=\${kv#*=}" ;;
      *) echo "DEAMON: Bad parm $kv"; exit ;;
    esac
  done
}
DEAMON_debug_print()
{
  [ -n "$DEAMON_DEBUG" ] && echo "[DEAMON] $1"
}

DEAMON_on_exit()
{
  if [ -f  $DEAMON_PID_PATH/$DEAMON_PID_NAME-exec.pid ] ; then
    kill $(cat $DEAMON_PID_PATH/$DEAMON_PID_NAME-exec.pid) 2>/dev/null
    rm -rf $DEAMON_PID_PATH/$DEAMON_PID_NAME-exec.pid
  fi

  rm -rf $DEAMON_PID_PATH/$DEAMON_PID_NAME.pid
  exit
}

# Prepare
DEAMON_parse_env

[ $# -lt 2 ] && exit

if [ -n "$DEAMON_INSTANCE_NAME" ]; then
  DEAMON_PID_NAME=$DEAMON_INSTANCE_NAME
elif [ -n "$DEAMON_NAME" ]; then
  DEAMON_PID_NAME=$DEAMON_NAME
else
  echo "DEAMON: No pid name"
  exit
fi

DEAMON_PID_NAME=dm-$DEAMON_PID_NAME
DEAMON_SERVICE_FAILED_COUNT=0
DEAMON_SCRIPT_PID=$$

if [ "$DEAMON_CMD" == "-k" ] ; then
  if [ -f $DEAMON_PID_PATH/$DEAMON_PID_NAME.pid ] ; then
    kill $(cat $DEAMON_PID_PATH/$DEAMON_PID_NAME.pid) 2>/dev/null
    rm -rf $DEAMON_PID_PATH/$DEAMON_PID_NAME.pid
  fi

  if [ -f $DEAMON_PID_PATH/$DEAMON_PID_NAME-exec.pid ] ; then
    kill $(cat $DEAMON_PID_PATH/$DEAMON_PID_NAME-exec.pid  2>/dev/null) 2>/dev/null
    rm -rf $DEAMON_PID_PATH/$DEAMON_PID_NAME-exec.pid
  fi

  exit
fi

[ -f $DEAMON_PID_PATH/$DEAMON_PID_NAME.pid ] && exit

DEAMON_debug_print "Pid=$DEAMON_SCRIPT_PID"
trap 'DEAMON_on_exit' SIGHUP SIGINT SIGQUIT SIGTSTP SIGTERM
echo $DEAMON_SCRIPT_PID > $DEAMON_PID_PATH/$DEAMON_PID_NAME.pid

[ -n "$DEAMON_UMASK" ] && umask $DEAMON_UMASK
[ -n "$DEAMON_LIMIT_NOFILE" ] && ulimit -n $DEAMON_LIMIT_NOFILE

# Run

DEAMON_debug_print "First delay $DEAMON_FIRST_DELAY"
[ -n "$DEAMON_FIRST_DELAY" ] && DEAMON_exec_with_pid "sleep $DEAMON_FIRST_DELAY"

DEAMON_SERVICE_FAILED_COUNT=0
while [ $DEAMON_SERVICE_FAILED_COUNT -lt $DEAMON_SERVICE_RETRY ]
do
  DEAMON_debug_print "Run cmd cnt=$DEAMON_SERVICE_FAILED_COUNT"
  DEAMON_SERVICE_EXEC_START_TIME=$(DEAMON_get_time_s)
  [ -n "$DEAMON_CMD" ] && DEAMON_exec_with_pid "$DEAMON_CMD"
  DEAMON_SERVICE_EXEC_OVER_TIME=$(DEAMON_get_time_s)
  if [ $(expr $DEAMON_SERVICE_EXEC_OVER_TIME - $DEAMON_SERVICE_EXEC_START_TIME) -ge $DEAMON_SERVICE_THRESHOLD ]; then
    DEAMON_debug_print "Run success time=$(expr $DEAMON_SERVICE_EXEC_OVER_TIME - $DEAMON_SERVICE_EXEC_START_TIME)"
    DEAMON_SERVICE_FAILED_COUNT=0
  else
    DEAMON_debug_print "Run failed time=$(expr $DEAMON_SERVICE_EXEC_OVER_TIME - $DEAMON_SERVICE_EXEC_START_TIME)"
    DEAMON_SERVICE_FAILED_COUNT=$(expr $DEAMON_SERVICE_FAILED_COUNT + 1)
  fi
  DEAMON_debug_print "Wait timeout $DEAMON_SERVICE_TIMEOUT"
  [ -n "$DEAMON_SERVICE_TIMEOUT" ] && [ $DEAMON_SERVICE_FAILED_COUNT -lt $DEAMON_SERVICE_RETRY ] && DEAMON_exec_with_pid "sleep $DEAMON_SERVICE_TIMEOUT"
done

DEAMON_debug_print "Run over"

rm -rf $DEAMON_PID_PATH/$DEAMON_PID_NAME.pid













































