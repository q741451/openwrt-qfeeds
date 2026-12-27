'use strict';
'require baseclass';
'require uci';

return baseclass.extend({
	// Whether a section of the type has the name, for keep().
	named: function(type) {
		return function(v) {
			return uci.sections('shadowsocks', type).some(function(sec) { return sec.name === v; });
		};
	},

	// A ListValue that refers to another section by name. A name whose
	// section is gone shows as "<name> (missing)" and fails validation,
	// instead of the dropdown falling back to its first choice on save.
	// choices(), if given, lists the values each time the widget renders.
	keep: function(o, exists, choices) {
		var render = o.renderWidget, validate = o.validate, text = o.textvalue;

		o.renderWidget = function(sid) {
			var v = this.cfgvalue(sid);
			if (choices) {
				this.keylist = [];
				this.vallist = [];
				choices().forEach(L.bind(function(c) { this.value(c); }, this));
			}
			if (v != null && v !== '' && this.keylist.indexOf(v) < 0)
				this.value(v, _('%s (missing)').format(v));
			return render.apply(this, arguments);
		};
		o.validate = function(sid, value) {
			if (value != null && value !== '' && !exists(value))
				return _('%s does not exist').format(value);
			return validate.apply(this, arguments);
		};
		o.textvalue = function(sid) {
			var v = this.cfgvalue(sid);
			if (v != null && v !== '' && !exists(v))
				return _('%s (missing)').format(v);
			return text.apply(this, arguments);
		};
		return o;
	},

	// A name that can only be set when its section is created: sections
	// that exist when the page loads show it read only.
	fixedName: function(o, type) {
		var render = o.renderWidget, known = {};

		uci.sections('shadowsocks', type).forEach(function(sec) {
			known[sec['.name']] = true;
		});
		o.renderWidget = function(sid) {
			this.readonly = known[sid] ? true : null;
			return render.apply(this, arguments);
		};
		return o;
	},

	// Whether following zone -> servers -> front zone from startZone reaches
	// targetZone or targetServer (catches 1-hop and multi-hop front loops).
	frontLoop: function(startZone, targetZone, targetServer) {
		var queue = startZone ? [ startZone ] : [];
		var seen = {};
		while (queue.length) {
			var zname = queue.shift();
			if (seen[zname])
				continue;
			seen[zname] = true;
			if (targetZone && zname === targetZone)
				return true;
			var z = uci.sections('shadowsocks', 'zone').filter(function(x) { return x.name === zname; })[0];
			if (!z)
				continue;
			var srvs = [ z.tcp_server, z.udp_server, z.dns_server ];
			for (var i = 0; i < srvs.length; i++) {
				var srv = srvs[i];
				if (!srv)
					continue;
				if (targetServer && srv === targetServer)
					return true;
				var next = uci.get('shadowsocks', srv, 'front');
				if (next && !seen[next])
					queue.push(next);
			}
		}
		return false;
	}
});
