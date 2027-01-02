'use strict';
'require view';
'require form';
'require uci';
'require network';
'require fs';
'require shadowsocks.refs as refs';

// Grid columns show ListValue labels instead of raw values.
function listText(sid) {
	var v = this.cfgvalue(sid);
	if (v == null)
		v = this.default;
	var i = this.keylist.indexOf(v);
	return i < 0 ? v : this.vallist[i];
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

return view.extend({
	load: function() {
		return Promise.all([
			uci.load('shadowsocks'),
			uci.load('firewall'),
			network.getNetworks(),
			network.getHostHints(),
			L.resolveDefault(fs.lines('/etc/passwd'), [])
		]);
	},

	render: function(data) {
		var networks = data[2] || [];
		var hosts = data[3];
		var users = data[4].map(function(l) { return l.split(/:/)[0]; }).filter(Boolean);
		var profiles = uci.sections('shadowsocks', 'profile').map(function(sec) {
			return sec.name;
		}).filter(Boolean);
		// unassigned hosts and the router ask the dnsmasq on port 53: profiles
		// on it, and the current one so that it shows as is
		function port53Profiles(option) {
			var current = uci.get_first('shadowsocks', 'general', option);
			return uci.sections('shadowsocks', 'profile').filter(function(sec) {
				return !sec.redirect_port || sec.redirect_port === '53' || sec.name === current;
			}).map(function(sec) {
				return sec.name;
			}).filter(Boolean);
		}
		function needsPort53(sid, value) {
			var p = uci.sections('shadowsocks', 'profile').filter(function(x) { return x.name === value; })[0];
			var port = p && p.redirect_port;
			return !port || port === '53' ? true : _('Needs a profile with DNS port 53');
		}

		// offer every device but those of the firewall zone wan
		var wanNets = [];
		uci.sections('firewall', 'zone').forEach(function(z) {
			if (z.name === 'wan')
				wanNets = wanNets.concat(L.toArray(z.network));
		});
		var lanIfaces = {};
		networks.forEach(function(net) {
			var name = net.getName();
			var dev = net.getDevice();
			if (name !== 'loopback' && wanNets.indexOf(name) < 0 && dev)
				lanIfaces[dev.getName()] = dev.getI18n();
		});

		var m = new form.Map('shadowsocks', _('ShadowSocks') + ' - ' + _('Access Control'));
		var s, o;

		s = m.section(form.TypedSection, 'general', _('LAN'), _('Where the proxy applies, and the profiles of unassigned hosts and the router'));
		s.anonymous = true;

		// a family switched off keeps the fronts and the DNS redirect
		[ [ 'ipv4', 'IPv4', 'lan_ifaces', _('IPv4 Interface'), _('All') ],
		  [ 'ipv6', 'IPv6', 'lan_ifaces6', _('IPv6 Interface'), _('Firewall zone lan') ] ].forEach(function(f) {
			o = s.option(form.Flag, f[0], f[1]);
			o.default = '1';
			o.rmempty = false;

			o = s.option(form.MultiValue, f[2], f[3]);
			Object.keys(lanIfaces).forEach(function(name) {
				o.value(name, lanIfaces[name]);
			});
			o.placeholder = f[4];
			o.description = _('Interfaces whose traffic is proxied');
			o.depends(f[0], '1');
		});

		o = s.option(form.ListValue, 'default_profile', _('Default Profile'));
		o.description = _('For unassigned hosts');
		port53Profiles('default_profile').forEach(function(p) { o.value(p); });
		o.rmempty = false;
		o.validate = needsPort53;
		refs.keep(o, refs.named('profile'));

		o = s.option(form.ListValue, 'self_proxy', _('Router'));
		o.description = _('Traffic of the router itself');
		o.value('default', _('Default Profile'));
		o.value('profile', _('Profile', 'shadowsocks profile'));
		o.value('none', _('Disable'));
		o.default = 'default';

		o = s.option(form.ListValue, 'self_profile', _('Router Profile'));
		port53Profiles('self_profile').forEach(function(p) { o.value(p); });
		o.depends('self_proxy', 'profile');
		o.rmempty = false;
		o.validate = needsPort53;
		refs.keep(o, refs.named('profile'));

		s = m.section(form.GridSection, 'lan_hosts', _('Hosts'), _('Assign profiles by IP, MAC or router user; others use the default profile, users the router\'s'));
		s.anonymous = true;
		s.addremove = true;
		s.sortable = true;
		s.nodescriptions = true;

		o = s.option(form.Flag, 'enable', _('Enable'));
		o.default = '1';
		o.editable = true;
		o.rmempty = false;

		// IP / CIDR: that family (VPN clients have no MAC); MAC: both
		// families, directly attached hosts only; user: processes of the
		// router running as that user. Hosts not listed follow the default
		// profile, users the router's.
		var known = Object.keys(hosts.hosts || {}).sort().map(function(mac) {
			return { mac: mac.toUpperCase(), ip: hosts.getIPAddrByMACAddr(mac) };
		}).filter(function(h) { return h.ip; });
		function hostLabel(type, v) {
			var h = known.filter(function(h) { return h[type] === v; })[0];
			return h ? v + ' (' + (type === 'mac' ? h.ip : h.mac) + ')' : v;
		}

		o = s.option(form.ListValue, 'type', _('Type'));
		o.value('ip', 'IP');
		o.value('mac', 'MAC');
		o.value('user', _('User'));
		o.default = 'ip';
		o.rmempty = false;
		o.textvalue = listText;

		[ [ 'ip', 'ipaddr' ], [ 'mac', 'macaddr' ] ].forEach(function(t) {
			o = s.option(form.Value, t[0], _('Host'));
			known.forEach(function(h) { o.value(h[t[0]], hostLabel(t[0], h[t[0]])); });
			o.datatype = t[1];
			if (t[0] === 'ip')
				o.description = _('This family only; use MAC for LAN devices with IPv6');
			o.depends('type', t[0]);
			o.rmempty = false;
			o.modalonly = true;
		});

		o = s.option(form.Value, 'user', _('User'));
		users.forEach(function(u) { o.value(u); });
		o.description = _('User of router processes');
		o.depends('type', 'user');
		o.rmempty = false;
		o.modalonly = true;
		o.validate = function(sid, value) {
			return /^[a-z_][a-z0-9_-]{0,31}$/.test(value) ? true : _('Expecting: %s', 'shadowsocks validation').format(_('user name'));
		};

		o = s.option(form.DummyValue, '_host', _('Host'));
		o.modalonly = false;
		o.cfgvalue = function(sid) {
			var type = uci.get('shadowsocks', sid, 'type');
			return hostLabel(type, uci.get('shadowsocks', sid, type) || '');
		};

		o = s.option(form.ListValue, 'profile', _('Profile', 'shadowsocks profile'));
		profiles.forEach(function(p) { o.value(p); });
		o.rmempty = false;
		o.textvalue = listText;
		refs.keep(o, refs.named('profile'));

		o = s.option(form.Value, 'remark', _('Remark'));
		o.optional = true;

		return m.render().then(skipLegacyDepends);
	}
});
