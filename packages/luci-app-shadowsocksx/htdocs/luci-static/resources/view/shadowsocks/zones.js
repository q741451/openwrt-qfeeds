'use strict';
'require view';
'require form';
'require uci';
'require poll';
'require validation';
'require shadowsocks.status as status';
'require shadowsocks.refs as refs';

// Grid columns show ListValue labels instead of raw values.
function listText(sid) {
	var v = this.cfgvalue(sid);
	if (v == null)
		v = this.default;
	var i = this.keylist.indexOf(v);
	return i < 0 ? v : this.vallist[i];
}

// Names end up in set and chain names: a pattern, unique within the type.
function checkName(type, sid, value, re, hint) {
	if (!re.test(value))
		return hint;
	var dup = uci.sections('shadowsocks', type).some(function(sec) {
		return sec['.name'] !== sid && sec.name === value;
	});
	return dup ? _('Already used') : true;
}

// LuCI 19.07 runs the legacy cbi.js dependency code after rendering the view;
// it cannot read JS widgets and deletes rows with dependencies. It only takes
// rows with data-index, which the JS form does not use.
function skipLegacyDepends(node) {
	node.querySelectorAll('[data-index]').forEach(function(el) {
		el.removeAttribute('data-index');
	});
	return node;
}

// Value of another option in the same form (sections have no formvalue()
// on LuCI 19.07).
function formValue(opt, sid, name) {
	var o = opt.map.lookupOption(name, sid);
	return o ? o[0].formvalue(o[1]) : null;
}

// Whether a server option is set (not "nil", the default).
function isSet(sid, server) {
	return (uci.get('shadowsocks', sid, server) || 'nil') !== 'nil';
}

// Whether a TCP/UDP exit points to an actual proxy server (needs port/process).
function isProxyServer(sid, server) {
	var v = uci.get('shadowsocks', sid, server) || 'nil';
	return v !== 'nil' && v !== 'reject' && v !== 'drop';
}

// Show an option only when the given server option is not "nil".
function whenSet(o, server) {
	var dep = { '!reverse': true };
	dep[server] = 'nil';
	o.depends(dep);
	return o;
}

return view.extend({
	load: function() {
		return uci.load('shadowsocks');
	},

	render: function() {
		var m, s, o;
		var servers = uci.sections('shadowsocks', 'servers').map(function(sec) {
			return sec['.name'];
		});

		function whenProxyServer(opt, field) {
			if (servers.length)
				servers.forEach(function(v) { opt.depends(field, v); });
			else
				opt.depends(field, '__none__');
			return opt;
		}

		function serverOption(name, title, none, extras, filter) {
			var o = s.taboption('general', form.ListValue, name, title);
			var extraKeys = [];
			o.value('nil', none);
			(extras || []).forEach(function(e) {
				o.value(e[0], e[1]);
				extraKeys.push(e[0]);
			});
			servers.forEach(function(v) {
				if (!filter || filter(v))
					o.value(v);
			});
			o.default = 'nil';
			o.rmempty = false;
			o.textvalue = listText;
			// a server fronted by this zone would reach itself
			o.validate = function(sid, value) {
				return servers.indexOf(value) >= 0 && uci.get('shadowsocks', value, 'front') === formValue(this, sid, 'name')
					? _('This server uses this zone as front') : true;
			};
			return refs.keep(o, function(v) {
				return v === 'nil' || extraKeys.indexOf(v) >= 0 || servers.indexOf(v) >= 0;
			});
		}

		var ROLES = [
			{ role: 'tcp', server: 'tcp_server', proc: 'tcp_processes', shareLabel: _('Share TCP process') },
			{ role: 'udp', server: 'udp_server', proc: 'udp_processes', shareLabel: _('Share UDP process') },
			{ role: 'dns', server: 'dns_server', proc: 'dns_processes', shareLabel: _('Share DNS process') }
		];

		function canShare(srv, r1, r2) {
			if (!srv || r1 === r2 || servers.indexOf(srv) < 0)
				return false;
			var stype = uci.get('shadowsocks', srv, 'type') || 'ss';
			if (stype === 'ss' || stype === 'socks5')
				return r1 !== 'dns' && r2 !== 'dns';
			return stype === 'other';
		}

		function processesOption(tab, role, name, title) {
			var o = s.taboption(tab, form.ListValue, name, title);
			for (var i = 1; i <= 8; i++)
				o.value(String(i));
			ROLES.forEach(function(r) {
				if (r.role !== role)
					o.value('share_' + r.role, r.shareLabel);
			});
			o.default = '1';
			o.modalonly = true;
			o.validate = function(sid, value) {
				if (!value || value.indexOf('share_') !== 0)
					return true;
				var target = value.slice(6);
				var mySrv = formValue(this, sid, role + '_server');
				var tSrv = formValue(this, sid, target + '_server');
				var tProc = formValue(this, sid, target + '_processes') || '1';
				if (!mySrv || mySrv !== tSrv || !canShare(mySrv, role, target) || tProc.indexOf('share_') === 0)
					return _('Cannot share process with this role');
				return true;
			};
			var baseRender = o.renderWidget;
			o.renderWidget = function(sid, option_index, cfgvalue) {
				var node = baseRender.call(this, sid, option_index, cfgvalue);
				var sync = function() {
					var sel = node.querySelector('select');
					if (!sel)
						return;
					var getVal = function(field, def) {
						var el = document.querySelector('select[id$=".' + sid + '.' + field + '"]');
						return el ? el.value : (uci.get('shadowsocks', sid, field) || def);
					};
					var mySrv = getVal(role + '_server', 'nil');
					ROLES.forEach(function(r) {
						if (r.role === role)
							return;
						var key = 'share_' + r.role;
						var opt = sel.querySelector('option[value="' + key + '"]');
						var tSrv = getVal(r.server, 'nil');
						var tProc = getVal(r.proc, '1');
						var ok = mySrv === tSrv && canShare(mySrv, role, r.role) && tProc.indexOf('share_') !== 0;
						if (opt) {
							opt.hidden = !ok;
							opt.disabled = !ok;
						}
						if (!ok && sel.value === key) {
							sel.value = '1';
							sel.dispatchEvent(new Event('change', { bubbles: true }));
						}
					});
				};
				window.setTimeout(function() {
					sync();
					[ 'tcp_server', 'udp_server', 'dns_server', 'tcp_processes', 'udp_processes', 'dns_processes' ].forEach(function(f) {
						if (f === name)
							return;
						var el = document.querySelector('select[id$=".' + sid + '.' + f + '"]');
						if (el)
							el.addEventListener('change', sync);
					});
				}, 0);
				return node;
			};
			return o;
		}

		m = new form.Map('shadowsocks', _('ShadowSocks') + ' - ' + _('Zones & IP Sets'));

		// [[ Zones ]] profiles pick and order them
		s = m.section(form.GridSection, 'zone', _('Zones'), _('Pick a server for TCP, UDP and DNS to make an exit; profiles then use it'));
		s.anonymous = true;
		s.addremove = true;
		s.nodescriptions = true;
		s.tab('general', _('General'));
		s.tab('proxy', _('Transparent Proxy'));
		s.tab('dns', _('DNS'));

		o = s.taboption('general', form.Flag, 'enable', _('Enable'));
		o.default = '1';
		o.editable = true;
		o.rmempty = false;

		o = s.taboption('general', form.Value, 'name', _('Name'));
		o.rmempty = false;
		o.validate = function(sid, value) {
			return checkName('zone', sid, value, /^[a-z][a-z0-9_]{0,8}$/, _('a-z 0-9 _, starts with a letter, at most 9'));
		};
		refs.fixedName(o, 'zone');

		var exitActions = [
			[ 'reject', _('Reject', 'zone exit') ],
			[ 'drop', _('Drop', 'zone exit') ]
		];
		serverOption('tcp_server', 'TCP', _('Direct'), exitActions);
		serverOption('udp_server', 'UDP', _('Direct'), exitActions);

		// grid columns follow the definition order: port after UDP, DNS port
		// after DNS
		o = s.taboption('proxy', form.Value, 'port', _('Port'));
		o.description = _('Transparent proxy port, TCP and UDP');
		o.datatype = 'port';
		o.rmempty = false;
		if (servers.length) {
			servers.forEach(function(v) {
				o.depends('tcp_server', v);
				o.depends('udp_server', v);
			});
		} else {
			o.depends('tcp_server', '__none__');
		}
		o.textvalue = function(sid) {
			return isProxyServer(sid, 'tcp_server') || isProxyServer(sid, 'udp_server') ? this.cfgvalue(sid) : null;
		};

		whenProxyServer(processesOption('proxy', 'tcp', 'tcp_processes', _('TCP Processes')), 'tcp_server');
		whenProxyServer(processesOption('proxy', 'udp', 'udp_processes', _('UDP Processes')), 'udp_server');

		// direct: a dnsmultizone forwarding to the WAN DNS
		// via_udp / via_tcp: a dnsmultizone with SO_MARK steered through this zone's exit
		var dnsOpt = serverOption('dns_server', 'DNS', _('Disable'), [
			[ 'direct', _('Direct') ],
			[ 'via_udp', _('Via UDP') ],
			[ 'via_tcp', _('Via TCP') ]
		], function(v) {
			return uci.get('shadowsocks', v, 'type') !== 'socks5';
		});
		var baseDnsValidate = dnsOpt.validate;
		dnsOpt.validate = function(sid, value) {
			if (value === 'via_udp' && servers.indexOf(formValue(this, sid, 'udp_server')) < 0)
				return _('Requires a UDP exit server');
			if (value === 'via_tcp' && servers.indexOf(formValue(this, sid, 'tcp_server')) < 0)
				return _('Requires a TCP exit server');
			if (servers.indexOf(value) >= 0 && uci.get('shadowsocks', value, 'type') === 'socks5')
				return _('SOCKS5 does not support DNS; use Via TCP or Via UDP');
			return baseDnsValidate.call(this, sid, value);
		};
		var baseDnsRender = dnsOpt.renderWidget;
		dnsOpt.renderWidget = function(sid, option_index, cfgvalue) {
			var node = baseDnsRender.call(this, sid, option_index, cfgvalue);
			var sync = function() {
				var sel = node.querySelector('select');
				[ [ 'via_udp', 'udp_server' ], [ 'via_tcp', 'tcp_server' ] ].forEach(function(pair) {
					var opt = sel && sel.querySelector('option[value="' + pair[0] + '"]');
					var exitSel = document.querySelector('select[id$=".' + sid + '.' + pair[1] + '"]');
					var exitVal = exitSel ? exitSel.value : uci.get('shadowsocks', sid, pair[1]);
					var hasExit = servers.indexOf(exitVal) >= 0;
					if (opt) {
						opt.hidden = !hasExit;
						opt.disabled = !hasExit;
					}
					if (!hasExit && sel && sel.value === pair[0]) {
						sel.value = 'nil';
						sel.dispatchEvent(new Event('change', { bubbles: true }));
					}
				});
			};
			window.setTimeout(function() {
				sync();
				[ 'udp_server', 'tcp_server' ].forEach(function(f) {
					var exitSel = document.querySelector('select[id$=".' + sid + '.' + f + '"]');
					if (exitSel)
						exitSel.addEventListener('change', sync);
				});
			}, 0);
			return node;
		};

		// upstream and process count belong to a server, not to direct DNS;
		// via_udp / via_tcp also take an IP upstream, without dns_processes
		// an other-type command takes the upstream only if it asks for it
		o = s.taboption('dns', form.Value, 'dns_host', _('DNS Upstream'));
		o.description = _('As seen from the server');
		o.datatype = 'host';
		o.modalonly = true;
		o.depends('dns_server', 'via_udp');
		o.depends('dns_server', 'via_tcp');
		servers.forEach(function(v) { o.depends('dns_server', v); });
		o.validate = function(sid, value) {
			var srv = formValue(this, sid, 'dns_server');
			if (srv === 'via_udp' || srv === 'via_tcp') {
				if (!value)
					return _('Expecting: %s', 'shadowsocks validation').format(_('non-empty value', 'shadowsocks validation'));
				if (!validation.parseIPv4(value) && !validation.parseIPv6(value))
					return _('Expecting an IP address');
				return true;
			}
			if (value || servers.indexOf(srv) < 0)
				return true;
			return uci.get('shadowsocks', srv, 'type') === 'other' && !/%DNS_(HOST|PORT)%/.test(uci.get('shadowsocks', srv, 'cmd') || '')
				? true : _('Expecting: %s', 'shadowsocks validation').format(_('non-empty value', 'shadowsocks validation'));
		};

		o = s.taboption('dns', form.Value, 'dns_host_port', _('DNS Upstream Port'));
		o.datatype = 'port';
		o.placeholder = '53';
		o.modalonly = true;
		o.depends('dns_server', 'via_udp');
		o.depends('dns_server', 'via_tcp');
		servers.forEach(function(v) { o.depends('dns_server', v); });

		o = s.taboption('dns', form.Value, 'dns_port', _('DNS Port'));
		o.description = _('Local port of the zone DNS');
		o.datatype = 'port';
		o.rmempty = false;
		whenSet(o, 'dns_server');
		o.textvalue = function(sid) {
			return isSet(sid, 'dns_server') ? this.cfgvalue(sid) : null;
		};

		o = processesOption('dns', 'dns', 'dns_processes', _('DNS Processes'));
		servers.forEach(function(v) { o.depends('dns_server', v); });

		o = s.taboption('dns', form.Flag, 'deny_nxdomain', _('NXDOMAIN falls through'));
		o.description = _('For an upstream that blocks domains with NXDOMAIN');
		o.modalonly = true;
		whenSet(o, 'dns_server');

		o = s.taboption('general', form.DummyValue, '_status', _('Status'));
		o.modalonly = false;
		o.textvalue = function(sid) {
			return E('span', { 'data-zone-status': sid }, '…');
		};

		// [[ IP Sets ]] referenced by the IP rules of profiles
		s = m.section(form.GridSection, 'ipset', _('IP Sets'), _('Add address list files, then use them in the IP rules of a profile'));
		s.anonymous = true;
		s.addremove = true;
		s.nodescriptions = true;

		o = s.option(form.Value, 'name', _('Name'));
		o.rmempty = false;
		o.validate = function(sid, value) {
			return checkName('ipset', sid, value, /^[a-z][a-z0-9]{0,14}$/, _('a-z 0-9, starts with a letter, at most 15'));
		};
		refs.fixedName(o, 'ipset');

		// the file holds addresses of this family only
		o = s.option(form.ListValue, 'family', _('Protocol'));
		o.value('ipv4', 'IPv4');
		o.value('ipv6', 'IPv6');
		o.default = 'ipv4';
		o.rmempty = false;
		o.textvalue = listText;

		o = s.option(form.Value, 'file', _('File'));
		o.rmempty = false;

		// status shows with the page, then every 5 seconds
		return Promise.all([ m.render(), status.load() ]).then(function(res) {
			var node = skipLegacyDepends(res[0]);
			status.fillZones(node, res[1]);
			poll.add(function() {
				return status.load().then(function(st) {
					status.fillZones(node, st);
				});
			}, 5);
			return node;
		});
	}
});
