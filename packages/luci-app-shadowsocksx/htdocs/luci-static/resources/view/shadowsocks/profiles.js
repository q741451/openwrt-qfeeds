'use strict';
'require view';
'require form';
'require uci';
'require poll';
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

// Order is priority: keep drag-to-reorder, but clicking a column header
// must not re-sort (and thereby reorder) the sections.
function noHeaderSort() {}

// LuCI 19.07 runs the legacy cbi.js dependency code after rendering the view;
// it cannot read JS widgets and deletes rows with dependencies. It only takes
// rows with data-index, which the JS form does not use.
function skipLegacyDepends(node) {
	node.querySelectorAll('[data-index]').forEach(function(el) {
		el.removeAttribute('data-index');
	});
	return node;
}

function names(type) {
	return uci.sections('shadowsocks', type).map(function(sec) {
		return sec.name;
	}).filter(Boolean);
}

// Zones a profile refers to, in order.
function profileZones(profile) {
	return uci.sections('shadowsocks', 'pzone').filter(function(sec) {
		return sec.profile === profile;
	}).map(function(sec) { return sec.zone; });
}

// "Running" when the profile's dnsmultizone runs and listens and its DNS
// redirect port (other than 53) is bound, else what is not, e.g. "DNS 0/1".
function profileStatus(sid, st) {
	var name = uci.get('shadowsocks', sid, 'name');
	var dnsPort = +uci.get('shadowsocks', sid, 'dns_port');
	var udp = st.ports.udp || [];
	var parts = [];

	if (uci.get('shadowsocks', sid, 'enable') === '0')
		return _('Disabled');

	if (dnsPort) {
		var inst = st.instances['dnsmz-' + name];
		if (!inst || !inst.running)
			parts.push('DNS 0/1');
		else if (udp.indexOf(dnsPort) < 0)
			parts.push('DNS ' + _('not listening'));
	}
	var redirectRaw = uci.get('shadowsocks', sid, 'redirect_port');
	var redirectPort = (redirectRaw === 'reject' || redirectRaw === 'drop') ? 0 : +redirectRaw;
	if (redirectPort && redirectPort !== 53 && udp.indexOf(redirectPort) < 0)
		parts.push(_('DNS Port') + ' ' + _('not listening'));

	return parts.length ? parts.join('  ') :
		dnsPort || (redirectPort && redirectPort !== 53) ? _('Running') : null;
}

function isProxyServer(z, server) {
	var v = z[server] || 'nil';
	return v !== 'nil' && v !== 'reject' && v !== 'drop';
}

// Read only columns of a profile's zones: a server, or a port shown only
// where one of its servers is set.
var ZONE_COLUMNS = [
	{ opt: 'tcp_server', label: 'TCP', none: _('Direct') },
	{ opt: 'udp_server', label: 'UDP', none: _('Direct') },
	{ opt: 'port', label: _('Port'), servers: [ 'tcp_server', 'udp_server' ] },
	{ opt: 'dns_server', label: 'DNS', none: _('Disable') },
	{ opt: 'dns_port', label: _('DNS Port'), servers: [ 'dns_server' ] }
];

function zoneText(z, c) {
	var v;
	if (!z)
		return null;
	if (c.servers)
		return c.servers.some(function(sv) { return isProxyServer(z, sv); }) && z[c.opt] || null;
	v = z[c.opt] || 'nil';
	if (v === 'nil')
		return c.none;
	if (v === 'direct')
		return _('Direct');
	if (v === 'via_udp')
		return _('Via UDP');
	if (v === 'via_tcp')
		return _('Via TCP');
	if (v === 'reject')
		return _('Reject', 'zone exit');
	if (v === 'drop')
		return _('Drop', 'zone exit');
	return v;
}

return view.extend({
	load: function() {
		return uci.load('shadowsocks');
	},

	// The profiles and their DNS settings.
	renderProfiles: function() {
		var m, s, o;

		m = new form.Map('shadowsocks', _('ShadowSocks') + ' - ' + _('Profiles'));

		// order: a host in networks of two profiles takes the first
		s = m.section(form.GridSection, 'profile', null, _('A profile picks zones and rules, edited below; assign hosts in Access Control'));
		s.anonymous = true;
		s.addremove = true;
		s.sortable = true;
		s.handleSort = noHeaderSort;
		s.nodescriptions = true;

		o = s.option(form.Flag, 'enable', _('Enable'));
		o.default = '1';
		o.editable = true;
		o.rmempty = false;

		o = s.option(form.Value, 'name', _('Name'));
		o.rmempty = false;
		o.validate = function(sid, value) {
			if (!/^[a-z][a-z0-9]{0,8}$/.test(value))
				return _('a-z 0-9, starts with a letter, at most 9');
			var dup = uci.sections('shadowsocks', 'profile').some(function(sec) {
				return sec['.name'] !== sid && sec.name === value;
			});
			return dup ? _('Already used') : true;
		};
		refs.fixedName(o, 'profile');

		o = s.option(form.Value, 'dns_port', _('DNS Split Port'));
		o.description = _('Picks each answer among the zones by the IP rules');
		o.datatype = 'port';

		// queries of the profile's hosts to port 53 go here: a dnsmasq, one of
		// our DNS ports, or reject/drop; the default and the router's profile
		// stay on 53
		o = s.option(form.Value, 'redirect_port', _('DNS Port'));
		o.description = _('DNS of these hosts to the router goes here; empty: 53');
		o.placeholder = '53';
		o.value('reject', _('Reject', 'zone exit'));
		o.value('drop', _('Drop', 'zone exit'));
		var seenPorts = {};
		uci.sections('shadowsocks', 'zone').forEach(function(z) {
			if (z.enable !== '0' && z.name && z.dns_port && (z.dns_server || 'nil') !== 'nil' && !seenPorts[z.dns_port]) {
				seenPorts[z.dns_port] = true;
				o.value(z.dns_port, z.dns_port + ' (' + z.name + ')');
			}
		});
		uci.sections('shadowsocks', 'profile').forEach(function(p) {
			if (p.enable !== '0' && p.name && p.dns_port && !seenPorts[p.dns_port]) {
				seenPorts[p.dns_port] = true;
				o.value(p.dns_port, p.dns_port + ' (' + p.name + ')');
			}
		});
		o.textvalue = function(sid) {
			var v = this.cfgvalue(sid);
			if (v === 'reject')
				return _('Reject', 'zone exit');
			if (v === 'drop')
				return _('Drop', 'zone exit');
			return v;
		};
		o.validate = function(sid, value) {
			var name = uci.get('shadowsocks', sid, 'name');
			if (!value || value === '53')
				return true;
			if (value !== 'reject' && value !== 'drop') {
				if (!/^[0-9]+$/.test(value) || +value < 1 || +value > 65535)
					return _('Expecting a port number, reject or drop');
			}
			if (name === uci.get_first('shadowsocks', 'general', 'default_profile'))
				return _('The default profile uses port 53');
			if (uci.get_first('shadowsocks', 'general', 'self_proxy') === 'profile' &&
			    name === uci.get_first('shadowsocks', 'general', 'self_profile'))
				return _('The router profile uses port 53');
			return true;
		};

		// that dnsmasq's confdir, where the domain rules go
		o = s.option(form.Value, 'dnsmasq_dir', _('Dnsmasq Directory'));
		o.description = _('confdir of that dnsmasq, for the domain rules');

		o = s.option(form.DummyValue, '_status', _('Status'));
		o.modalonly = false;
		o.textvalue = function(sid) {
			return E('span', { 'data-profile-status': sid }, '…');
		};

		this.profileSection = s;
		return m;
	},

	// Zones, IP rules and domain rules of one profile.
	renderRules: function(cur) {
		var m, s, o;
		var zones = names('zone');
		var ipsets = names('ipset');

		function ofProfile(sec) {
			sec.anonymous = true;
			sec.addremove = true;
			sec.sortable = true;
			sec.handleSort = noHeaderSort;
			sec.nodescriptions = true;
			sec.filter = function(sid) {
				return uci.get('shadowsocks', sid, 'profile') === cur;
			};
			sec.handleAdd = function(ev) {
				var config_name = this.uciconfig || this.map.config,
				    section_id = uci.add(config_name, this.sectiontype);

				uci.set(config_name, section_id, 'profile', cur);
				this.addedSection = section_id;
				m.addedSection = section_id;
				return this.renderMoreOptionsModal(section_id);
			};
			return sec;
		}

		// IP rules: zones of the profile at the time the modal opens;
		// domain rules: any zone
		function zoneOption(sec, any) {
			var o = sec.option(form.ListValue, 'zone', _('Zone'));
			o.rmempty = false;
			if (any) {
				zones.forEach(function(z) { o.value(z); });
				return refs.keep(o, refs.named('zone'));
			}
			return refs.keep(o, function(v) {
				return profileZones(cur).indexOf(v) >= 0;
			}, function() {
				return profileZones(cur);
			});
		}

		function enableOption(sec) {
			var o = sec.option(form.Flag, 'enable', _('Enable'));
			o.default = '1';
			o.editable = true;
			o.rmempty = false;
		}

		m = new form.Map('shadowsocks');

		// [[ Zones ]] order is priority
		s = ofProfile(m.section(form.GridSection, 'pzone', _('Zones'), _('Add the zones of the IP rules; earlier ones first')));

		o = s.option(form.ListValue, 'zone', _('Zone'));
		zones.forEach(function(z) { o.value(z); });
		o.rmempty = false;
		o.validate = function(sid, value) {
			var dup = uci.sections('shadowsocks', 'pzone').some(function(sec) {
				return sec['.name'] !== sid && sec.profile === cur && sec.zone === value;
			});
			return dup ? _('Already used') : true;
		};
		refs.keep(o, refs.named('zone'));

		o = s.option(form.Flag, 'same_level', _('Same level'));
		o.description = _('Same DNS level as the zone above: the first matching answer wins');
		o.editable = true;

		function zoneOf(sid) {
			var name = uci.get('shadowsocks', sid, 'zone');
			return uci.sections('shadowsocks', 'zone').filter(function(x) { return x.name === name; })[0];
		}

		// read only: the zone's servers, ports and status
		ZONE_COLUMNS.forEach(function(c) {
			o = s.option(form.DummyValue, '_' + c.opt, c.label);
			o.modalonly = false;
			o.textvalue = function(sid) {
				return zoneText(zoneOf(sid), c);
			};
		});

		o = s.option(form.DummyValue, '_status', _('Status'));
		o.modalonly = false;
		o.textvalue = function(sid) {
			var z = zoneOf(sid);
			return z ? E('span', { 'data-zone-status': z['.name'] }, '…') : null;
		};

		// [[ IP Rules ]] order is order inside the zone
		s = ofProfile(m.section(form.GridSection, 'rule', _('IP Rules'), _('Pick an IP set and a zone: addresses in the set go via the zone; the rest is direct')));
		enableOption(s);
		zoneOption(s);

		o = s.option(form.ListValue, 'type', _('Type'));
		o.value('match', _('Match', 'IP rule type'));
		o.value('inverse', _('Inverse'));
		o.value('deny', _('Exclude'));
		o.description = _('Inverse: addresses not in the set; Exclude: those in it skip the zone');
		o.default = 'match';
		o.rmempty = false;
		o.textvalue = listText;

		o = s.option(form.ListValue, 'ipset', _('IP Set'));
		ipsets.forEach(function(l) { o.value(l); });
		o.rmempty = false;
		refs.keep(o, refs.named('ipset'));

		o = s.option(form.DummyValue, '_family', _('Protocol'));
		o.modalonly = false;
		o.textvalue = function(sid) {
			var l = uci.get('shadowsocks', sid, 'ipset');
			var sec = uci.sections('shadowsocks', 'ipset').filter(function(x) { return x.name === l; })[0];
			return sec ? (sec.family === 'ipv6' ? 'IPv6' : 'IPv4') : null;
		};

		// [[ Domain Rules ]] order is priority
		s = ofProfile(m.section(form.GridSection, 'domain', _('Domain Rules'), _('Pick a domain list and a zone: those domains go via the zone, before the IP rules')));
		enableOption(s);
		zoneOption(s, true);

		o = s.option(form.Value, 'file', _('File'));
		o.description = _('One domain per line');
		o.rmempty = false;

		// answers pass a dnsmultizone filter on this port
		o = s.option(form.ListValue, 'block', _('Block'));
		o.value('', _('None'));
		o.value('ipv4', 'IPv4');
		o.value('ipv6', 'IPv6');
		o.default = '';
		o.textvalue = listText;
		o.description = _('Drop the answers of this family');

		o = s.option(form.Value, 'block_port', _('Port'));
		o.description = _('Local port of the filter');
		o.datatype = 'port';
		o.depends('block', 'ipv4');
		o.depends('block', 'ipv6');
		o.rmempty = false;

		return m;
	},

	render: function() {
		var self = this;
		var profiles = names('profile');
		// profiles that are gone but still own zones or rules
		var missing = [];
		[ 'pzone', 'rule', 'domain' ].forEach(function(type) {
			uci.sections('shadowsocks', type).forEach(function(sec) {
				if (sec.profile && profiles.indexOf(sec.profile) < 0 && missing.indexOf(sec.profile) < 0)
					missing.push(sec.profile);
			});
		});
		var cur = decodeURIComponent(location.hash.slice(1));
		if (profiles.indexOf(cur) < 0 && missing.indexOf(cur) < 0)
			cur = profiles[0] || missing[0];

		var top = this.renderProfiles();
		var rules = cur ? this.renderRules(cur) : null;

		// a profile's zones and rules go with it
		this.profileSection.handleRemove = function(section_id, ev) {
			var name = uci.get('shadowsocks', section_id, 'name');
			return (rules ? rules.save(null, true) : Promise.resolve()).then(function() {
				[ 'pzone', 'rule', 'domain' ].forEach(function(type) {
					uci.sections('shadowsocks', type).forEach(function(sec) {
						if (sec.profile === name)
							uci.remove('shadowsocks', sec['.name']);
					});
				});
				uci.remove('shadowsocks', section_id);
				return top.save(null, true);
			}).then(function() {
				location.reload();
			});
		};

		var holder = E('div');
		var last;

		// statuses from the last poll
		function fill(root) {
			if (!last)
				return;
			root.querySelectorAll('[data-profile-status]').forEach(function(el) {
				status.show(el, profileStatus(el.getAttribute('data-profile-status'), last));
			});
			status.fillZones(root, last);
		}

		// switching keeps the unsaved changes of the shown profile
		var select = E('select', {
			'class': 'cbi-input-select',
			'change': function(ev) {
				var next = ev.target.value;
				return rules.save(null, true).then(function() {
					location.hash = encodeURIComponent(next);
					rules = self.renderRules(next);
					return rules.render();
				}).then(function(node) {
					holder.replaceChild(skipLegacyDepends(node), holder.firstChild);
					fill(holder);
				});
			}
		}, profiles.concat(missing).map(function(p) {
			return E('option', { 'value': p, 'selected': p === cur ? '' : null },
				missing.indexOf(p) < 0 ? p : _('%s (missing)').format(p));
		}));

		// status shows with the page, then every 5 seconds
		return Promise.all([ top.render(), rules ? rules.render() : null, status.load() ]).then(function(nodes) {
			var node = E('div', [ skipLegacyDepends(nodes[0]) ]);
			last = nodes[2];
			if (nodes[1]) {
				holder.appendChild(skipLegacyDepends(nodes[1]));
				node.appendChild(E('div', { 'class': 'cbi-section' }, [
					E('h3', _('Edit Profile')), select
				]));
				node.appendChild(holder);
			}
			fill(node);
			poll.add(function() {
				return status.load().then(function(st) {
					last = st;
					fill(node);
				});
			}, 5);
			return node;
		});
	}
});
