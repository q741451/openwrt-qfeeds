. /lib/functions.sh

NAME=easydeamon
EASY_DAEMON_CMD=/usr/bin/easydeamon.sh

parm_instance_name="$1"

handle_interface() {
    local config="$1"
    local is_kill="$2"

    config_get instance_deamon_name "$config" name
    config_get instance_cmd "$config" cmd
    config_get instance_deamon_parm "$config" deamon_parm

    instance_name="$instance_deamon_name""_""$config"

    if [ "$instance_deamon_name" != "$parm_instance_name" ] ; then
        return
    fi

    if [ "$is_kill" = "1" ] ; then
        $EASY_DAEMON_CMD $instance_name -k
    else
        $EASY_DAEMON_CMD $instance_name "$instance_cmd" "$instance_deamon_parm" > /dev/null 2>&1 &
    fi
}

handle_interface_list() {
    local config="$1"

    config_get instance_deamon_name "$config" name
    config_get instance_enable "$config" enable

    echo $instance_deamon_name $instance_enable
}

config_load $NAME

if [ "$1" == "-l" ] ; then
    config_foreach handle_interface_list instance
elif [ "$2" == "start" ] ; then
    config_foreach handle_interface instance 0
elif  [ "$2" == "stop" ] ; then
    config_foreach handle_interface instance 1
elif  [ "$2" == "restart" ] ; then
    config_foreach handle_interface instance 1
    sleep 1
    config_foreach handle_interface instance 0
fi






