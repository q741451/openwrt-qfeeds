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
	}
});
