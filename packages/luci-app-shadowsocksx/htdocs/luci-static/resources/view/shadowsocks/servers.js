'use strict';
'require view';
'require form';
'require uci';
'require rpc';
'require shadowsocks.refs as refs';

var callEnvironment = rpc.declare({
	object: 'luci.shadowsocksx',
	method: 'environment',
	expect: { }
});

// What the static shadowsocks-libev build supports
var encryptMethods = [
	'aes-128-gcm', 'aes-192-gcm', 'aes-256-gcm',
	'chacha20-ietf-poly1305', 'xchacha20-ietf-poly1305', 'chacha20', 'none'
];

// Value of another option in the same form (sections have no formvalue()
// on LuCI 19.07).
function formValue(opt, sid, name) {
	var o = opt.map.lookupOption(name, sid);
	return o ? o[0].formvalue(o[1]) : null;
}

return view.extend({
	load: function() {
		return Promise.all([
			callEnvironment(),
			uci.load('shadowsocks')
		]);
	},

	render: function(data) {
		var env = data[0] || {};
		var hasSSBins = !!env.has_ss_redir;
		var hasFastOpen = !!env.support_fast_open;
		var zones = uci.sections('shadowsocks', 'zone').map(function(sec) {
			return sec.name;
		}).filter(function(z) { return z; });

		var m = new form.Map('shadowsocks', _('ShadowSocks') + ' - ' + _('Servers'));

		// Named sections: zones reference servers by name, so the order is
		// cosmetic. Drag to reorder; header clicks must not re-sort.
		var s = m.section(form.GridSection, 'servers', null, _('Add proxy servers here, then pick them in Zones'));
		s.anonymous = false;
		s.addremove = true;
		s.sortable = true;
		s.handleSort = function() {};
		s.nodescriptions = true;

		s.tab('general', _('General'));
		s.tab('advanced', _('Advanced'));

		var type = s.option(form.ListValue, 'type', _('Server Type'));
		type.tab = 'general';
		if (hasSSBins)
			type.value('ss', 'Shadowsocks');
		// "Other" needs no probed binary -- it's a raw command line the
		// operator supplies themselves (see Command below), so it's
		// always offered regardless of what env.has_* reports.
		type.value('other', _('Other'));
		type.default = 'ss';
		type.rmempty = false;

		// An IP, or a name (A or AAAA) resolved through the WAN DNS at start.
		// The address also goes into the system-direct set.
		var addrType = s.option(form.ListValue, 'addr_type', _('Address Type'));
		addrType.tab = 'general';
		addrType.modalonly = true;
		addrType.value('ip', _('IP address'));
		addrType.value('ipv4', _('IPv4 domain'));
		addrType.value('ipv6', _('IPv6 domain'));
		addrType.default = 'ip';
		addrType.description = _('A domain is resolved through the WAN DNS at start');

		var server = s.option(form.Value, 'server', _('Server Address'));
		server.tab = 'general';
		server.datatype = 'or(ipaddr,hostname)';
		server.rmempty = false;
		// the datatype takes both; the type says which one is meant
		server.validate = function(sid, value) {
			var ip = (formValue(this, sid, 'addr_type') || 'ip') === 'ip';
			var looksIP = /^[0-9.]+$/.test(value || '') || (value || '').indexOf(':') >= 0;
			if (ip !== looksIP)
				return ip ? _('Expecting an IP address') : _('Expecting a domain name');
			return true;
		};

		// Reach the server through a zone's exits (TCP and UDP alike).
		var front = s.option(form.ListValue, 'front', _('Front'));
		front.tab = 'general';
		front.value('', _('None'));
		front.description = _('Reach this server through the exits of a zone');
		zones.forEach(function(z) { front.value(z); });
		front.validate = function(sid, value) {
			if (!value)
				return true;
			var used = uci.sections('shadowsocks', 'zone').some(function(z) {
				return z.name === value && [ z.tcp_server, z.udp_server, z.dns_server ].indexOf(sid) >= 0;
			});
			return used ? _('This zone uses this server') : true;
		};
		refs.keep(front, refs.named('zone'));

		var serverPort = s.option(form.Value, 'server_port', _('Server Port'));
		serverPort.tab = 'general';
		serverPort.datatype = 'port';
		serverPort.depends('type', 'ss');
		serverPort.rmempty = false;

		var cmd = s.option(form.Value, 'cmd', _('Command'), '%PORT% %SERVER% %DNS_HOST% %DNS_PORT%');
		cmd.tab = 'general';
		cmd.depends('type', 'other');
		cmd.rmempty = false;
		cmd.modalonly = true;
		// the resolved address reaches the command only through %SERVER%
		cmd.validate = function(sid, value) {
			return (formValue(this, sid, 'addr_type') || 'ip') !== 'ip' && (value || '').indexOf('%SERVER%') < 0
				? _('A domain needs %SERVER%') : true;
		};

		var tcpMode = s.option(form.ListValue, 'tcp_mode', _('TCP Mode'));
		tcpMode.tab = 'general';
		tcpMode.modalonly = true;
		tcpMode.value('redirect', 'REDIRECT');
		tcpMode.value('tproxy', 'TPROXY');
		tcpMode.default = 'redirect';
		tcpMode.description = _('Transparent proxy mode for TCP (REDIRECT or TPROXY)');

		var encryptMethod = s.option(form.ListValue, 'encrypt_method', _('Encrypt Method'));
		encryptMethod.tab = 'general';
		encryptMethods.forEach(function(v) {
			encryptMethod.value(v, v.toUpperCase());
		});
		encryptMethod.depends('type', 'ss');
		encryptMethod.rmempty = false;

		var password = s.option(form.Value, 'password', _('Password'));
		password.tab = 'general';
		password.password = true;
		password.modalonly = true;
		password.depends('type', 'ss');
		password.rmempty = false;

		var timeout = s.option(form.Value, 'timeout', _('Connection Timeout'));
		timeout.tab = 'advanced';
		timeout.datatype = 'uinteger';
		timeout.default = '180';
		timeout.rmempty = false;
		timeout.modalonly = true;
		timeout.depends('type', 'ss');

		if (hasFastOpen) {
			var fastOpen = s.option(form.Flag, 'fast_open', _('TCP Fast Open'));
			fastOpen.tab = 'advanced';
			fastOpen.modalonly = true;
			fastOpen.depends('type', 'ss');
		}

		var noDelay = s.option(form.Flag, 'no_delay', _('TCP no-delay'));
		noDelay.tab = 'advanced';
		noDelay.depends('type', 'ss');
		noDelay.modalonly = true;

		return m.render();
	}
});
