'use strict';
'require view';
'require form';
'require uci';

return view.extend({
	load: function() {
		return uci.load('shadowsocks');
	},

	render: function() {
		var m, s, o;

		m = new form.Map('shadowsocks', _('ShadowSocks') + ' - ' + _('Global Settings'));

		s = m.section(form.TypedSection, 'general');
		s.anonymous = true;

		o = s.option(form.Flag, 'enabled', _('Enable'));
		o.default = '0';
		o.rmempty = false;

		o = s.option(form.ListValue, 'startup_delay', _('Startup Delay'));
		o.value('0', _('Not enabled'));
		[5, 10, 15, 25, 40, 60].forEach(function(v) {
			o.value(String(v), _('%u seconds').format(v));
		});
		o.default = '0';

		// WAN DNS: for zones with direct DNS and for server domains
		o = s.option(form.Value, 'resolv_file', _('Resolv file'));
		o.description = _('WAN DNS servers, for direct DNS and server names');
		o.default = '/tmp/resolv.conf.d/resolv.conf.auto';
		o.rmempty = false;

		return m.render();
	}
});
