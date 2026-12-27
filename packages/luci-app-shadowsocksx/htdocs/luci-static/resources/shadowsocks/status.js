'use strict';
'require baseclass';
'require uci';
'require rpc';

var callStatus = rpc.declare({
	object: 'luci.shadowsocksx',
	method: 'status',
	expect: { }
});

var callPorts = rpc.declare({
	object: 'luci.shadowsocksx',
	method: 'ports',
	expect: { }
});

var ROLES = [
	{ role: 'tcp', label: 'TCP', server: 'tcp_server', port: 'port', proto: 'tcp' },
	{ role: 'udp', label: 'UDP', server: 'udp_server', port: 'port', proto: 'udp' },
	{ role: 'dns', label: 'DNS', server: 'dns_server', port: 'dns_port', proto: 'udp' }
];

return baseclass.extend({
	// Running procd instances and bound ports: { instances, ports }, or
	// null when they cannot be read (statuses stay as they are).
	load: function() {
		return Promise.all([ callStatus(), callPorts() ]).then(function(res) {
			var svc = res[0] && res[0].shadowsocks;
			return { instances: (svc && svc.instances) || {}, ports: res[1] || {} };
		}).catch(function() {
			return null;
		});
	},

	// "Running" when every role of a zone section runs and listens, else the
	// roles that do not, e.g. "UDP 1/2  DNS not listening".
	zone: function(sid, st) {
		var name = uci.get('shadowsocks', sid, 'name');
		var roles = 0;
		var parts = [];

		if (uci.get('shadowsocks', sid, 'enable') === '0')
			return _('Disabled');

		ROLES.forEach(function(r) {
			var srv = uci.get('shadowsocks', sid, r.server);
			if (!srv || srv === 'nil' || srv === 'reject' || srv === 'drop')
				return;

			roles++;
			var hostRole = r.role;
			var total = 1;
			if (srv !== 'direct' && srv !== 'via_udp' && srv !== 'via_tcp') {
				var proc = uci.get('shadowsocks', sid, r.role + '_processes') || '1';
				if (proc.indexOf('share_') === 0) {
					hostRole = proc.slice(6);
					total = +(uci.get('shadowsocks', sid, hostRole + '_processes') || 1);
				} else {
					total = +proc || 1;
				}
			}
			var port = +uci.get('shadowsocks', sid, r.port);
			var running = 0;
			for (var i = 1; i <= total; i++) {
				var inst = st.instances[name + '-' + hostRole + '-' + i];
				if (inst && inst.running)
					running++;
			}

			if (running > 0 && (st.ports[r.proto] || []).indexOf(port) < 0)
				parts.push(r.label + ' ' + _('not listening'));
			else if (running < total)
				parts.push(r.label + ' ' + running + '/' + total);
		});

		return parts.length ? parts.join('  ') : roles ? _('Running') : null;
	},

	// A status into its cell: "Running" green, a fault red, "Disabled" plain;
	// none reads like an empty grid cell.
	show: function(el, text) {
		el.textContent = '';
		el.style.color = text === _('Running') ? '#2e7d32' :
			text != null && text !== _('Disabled') ? '#c62828' : '';
		el.appendChild(text != null ? document.createTextNode(text) : E('em', _('none', 'shadowsocks status')));
	},

	// Fill every [data-zone-status] element under root.
	fillZones: function(root, st) {
		if (!st)
			return;
		root.querySelectorAll('[data-zone-status]').forEach(L.bind(function(el) {
			this.show(el, this.zone(el.getAttribute('data-zone-status'), st));
		}, this));
	}
});
