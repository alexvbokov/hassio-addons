#!/usr/bin/with-contenv bashio

echo "cloud_io (c) Alex Bokov 2022-2026"

# Generate key
KEY_PATH=/data/ssh_keys
if [ ! -d "$KEY_PATH" ]; then
    echo "[INFO] Setup private key"
    mkdir -p "$KEY_PATH"

	ssh-keygen -t ed25519 -N "" -f "${KEY_PATH}/autossh_ed25519"
else
    echo "[INFO] Restore private_keys"
fi

echo "[INFO] public key is:"
cat "${KEY_PATH}/autossh_ed25519.pub"

echo "[INFO] json config is:"
cat /data/options.json 


client_id=$(jq -r ".client_id" /data/options.json)
client_ssh=$(jq -r ".client_ssh" /data/options.json)
router_webui=$(jq -r ".router_webui" /data/options.json)

custom_host_enabled=$(jq -r ".custom_host_enabled" /data/options.json)
custom_host_ip=$(jq -r ".custom_host_ip" /data/options.json)
custom_host_port=$(jq -r ".custom_host_port" /data/options.json)


curl -s -X GET -H "Authorization: Bearer ${SUPERVISOR_TOKEN}" -H "Content-Type: application/json" http://supervisor/network/info > /data/networkinfo
hassio_ip=$( jq -r ".data.interfaces[] | .ipv4.address[]" /data/networkinfo | awk -F/ '{print $1}' )
router_ip=$( jq -r ".data.interfaces[] | .ipv4.gateway | select( . != null )" /data/networkinfo )


cloud_hostname='cloud.uzvhost.ru'
cloud_username='cloudio'
cloud_ssh_port=722
control_port=$((client_id))
monitor_port=$((control_port+1))


# export AUTOSSH_DEBUG=1


while true
do

	echo "loop start..."

	echo "[INFO] testing cloud ssh connection"
	ssh -o StrictHostKeyChecking=no -p $cloud_ssh_port $cloud_hostname 2>/dev/null || true

	if [ "$client_ssh" = true ]; then
		ssh_control_port=$((client_id+2))
		ssh_monitor_port=$((control_port+3))
		command_args="-M ${ssh_monitor_port} -R 0.0.0.0:${ssh_control_port}:${hassio_ip}:22 -N -q -o ServerAliveInterval=5 -o ServerAliveCountMax=1 ${cloud_username}@${cloud_hostname} -p ${cloud_ssh_port} -i ${KEY_PATH}/autossh_ed25519"
		echo "[INFO] command args: ${command_args}"
		/usr/bin/autossh ${command_args} &
	fi

	if [ "$router_webui" = true ]; then
		router_webui_control_port=$((client_id+4))
		router_webui_monitor_port=$((control_port+5))
		command_args="-M ${router_webui_monitor_port} -R 0.0.0.0:${router_webui_control_port}:${router_ip}:80 -N -q -o ServerAliveInterval=5 -o ServerAliveCountMax=1 ${cloud_username}@${cloud_hostname} -p ${cloud_ssh_port} -i ${KEY_PATH}/autossh_ed25519"
		echo "[INFO] command args: ${command_args}"
		/usr/bin/autossh ${command_args} &
	fi

	if [ "$custom_host_enabled" = true ]; then
		custom_host_control_port=$((client_id+6))
		custom_host_monitor_port=$((control_port+7))
		command_args="-M ${custom_host_monitor_port} -R 0.0.0.0:${custom_host_control_port}:${custom_host_ip}:${custom_host_port} -N -q -o ServerAliveInterval=5 -o ServerAliveCountMax=1 ${cloud_username}@${cloud_hostname} -p ${cloud_ssh_port} -i ${KEY_PATH}/autossh_ed25519"
		echo "[INFO] command args: ${command_args}"
		/usr/bin/autossh ${command_args} &
	fi

	command_args="-M ${monitor_port} -R 0.0.0.0:${control_port}:${hassio_ip}:8123 -N -q -o ServerAliveInterval=5 -o ServerAliveCountMax=1 ${cloud_username}@${cloud_hostname} -p ${cloud_ssh_port} -i ${KEY_PATH}/autossh_ed25519"
	echo "[INFO] command args: ${command_args}"
	/usr/bin/autossh ${command_args} || true
	
	echo "repeating in 60 sec..."
	sleep 60
	
done
