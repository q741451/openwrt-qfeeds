#define _POSIX_C_SOURCE 200809L
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdarg.h>

#define FIND_FILE_HTML "find-file/index.html"
#define REP_STRING_HOSTNAME "{{hostname|safe}}"
#define REP_STRING_CASESENSITIVECHECKED "{{casesensitivechecked|safe}}"
#define REP_STRING_SEARCHBOXVALUE "{{searchboxvalue|safe}}"
#define REP_STRING_WARNING "{{warning|safe}}"
#define REP_STRING_RESULTSLIST "{{resultslist|safe}}"
#define WARNING_HTML "<b>WARNING: Results truncated</b> (More than 500 returned by mlocate)<br><br>"
#define BASE_HEADER "Status: 200 OK\r\n"\
		"Content-Type: text/html;charset=utf-8\r\n"\
		"Cache-Control: no-cache\r\n"\
		"Expires: 0\r\n"\
		"\r\n"

#define CMD_UPDATEDB "updatedb"
#define CMD_LOCATE "locate"

/* Minimal growable string, standing in for std::string. */
typedef struct {
	char *data;
	size_t len;
	size_t cap;
} dstr;

static void dstr_init(dstr *s)
{
	s->cap = 64;
	s->data = malloc(s->cap);
	s->data[0] = '\0';
	s->len = 0;
}

static void dstr_free(dstr *s)
{
	free(s->data);
	s->data = NULL;
	s->len = 0;
	s->cap = 0;
}

static void dstr_reserve(dstr *s, size_t need)
{
	if (s->cap >= need)
		return;
	while (s->cap < need)
		s->cap *= 2;
	s->data = realloc(s->data, s->cap);
}

static void dstr_append_n(dstr *s, const char *p, size_t n)
{
	dstr_reserve(s, s->len + n + 1);
	memcpy(s->data + s->len, p, n);
	s->len += n;
	s->data[s->len] = '\0';
}

static void dstr_append(dstr *s, const char *p)
{
	dstr_append_n(s, p, strlen(p));
}

/* Minimal growable array of dstr, standing in for std::vector<std::string>. */
typedef struct {
	dstr *items;
	size_t count;
	size_t cap;
} dstr_vec;

static void dstr_vec_init(dstr_vec *v)
{
	v->cap = 8;
	v->count = 0;
	v->items = malloc(v->cap * sizeof(dstr));
}

static void dstr_vec_clear(dstr_vec *v)
{
	size_t i;
	for (i = 0; i < v->count; i++)
		dstr_free(&v->items[i]);
	v->count = 0;
}

static void dstr_vec_push(dstr_vec *v, dstr item)
{
	if (v->count == v->cap) {
		v->cap *= 2;
		v->items = realloc(v->items, v->cap * sizeof(dstr));
	}
	v->items[v->count++] = item;
}

static void dstr_vec_free(dstr_vec *v)
{
	dstr_vec_clear(v);
	free(v->items);
	v->items = NULL;
	v->cap = 0;
}

static dstr exec_with_output(const char *cmd)
{
	dstr result;
	char buffer[128];
	FILE *pipe;

	dstr_init(&result);
	pipe = popen(cmd, "r");
	if (!pipe) {
		fprintf(stderr, "popen() failed!\n");
		return result;
	}
	while (fgets(buffer, sizeof(buffer), pipe) != NULL)
		dstr_append(&result, buffer);
	pclose(pipe);
	return result;
}

static dstr file_to_string(const char *cFile)
{
	dstr result;
	FILE *f;
	char buf[4096];
	size_t n;

	dstr_init(&result);
	f = fopen(cFile, "rb");
	if (f) {
		while ((n = fread(buf, 1, sizeof(buf), f)) > 0)
			dstr_append_n(&result, buf, n);
		fclose(f);
	}
	return result;
}

static dstr url_decode(const char *cWebString)
{
	dstr result;
	const char *p = cWebString;

	dstr_init(&result);
	dstr_reserve(&result, strlen(cWebString) + 1);

	while (p[0] != 0) {
		if (p[0] == '+') {
			dstr_append_n(&result, " ", 1);
		} else if (p[0] == '%') {
			if (p[1] != 0 && p[2] != 0) {
				char cHEX[3] = { p[1], p[2], 0 };
				unsigned int uStr = 0;
				if (sscanf(cHEX, "%02X", &uStr) == 1 && uStr < 256) {
					char c = (char)uStr;
					dstr_append_n(&result, &c, 1);
					p += 3;
					continue;
				}
			}
			/* stray '%' with no valid hex pair: dropped, same as before */
		} else {
			dstr_append_n(&result, p, 1);
		}
		p++;
	}

	return result;
}

static void string_split(const char *cStr, const char *cSplit, dstr_vec *out, int bNoEmpty)
{
	const char *pCur = cStr;
	const char *pSplit;
	size_t szSplit = strlen(cSplit);
	dstr piece;

	while ((pSplit = strstr(pCur, cSplit)) != NULL) {
		dstr_init(&piece);
		dstr_append_n(&piece, pCur, (size_t)(pSplit - pCur));
		if (piece.len > 0 || !bNoEmpty)
			dstr_vec_push(out, piece);
		else
			dstr_free(&piece);
		pCur = pSplit + szSplit;
	}

	dstr_init(&piece);
	dstr_append(&piece, pCur);
	if (piece.len > 0 || !bNoEmpty)
		dstr_vec_push(out, piece);
	else
		dstr_free(&piece);
}

static dstr string_replace_once(const char *cStr, const char *cFrom, const char *cTo)
{
	dstr result;
	const char *cPtr;

	dstr_init(&result);
	cPtr = strstr(cStr, cFrom);
	if (cPtr != NULL) {
		if (cPtr - cStr > 0)
			dstr_append_n(&result, cStr, (size_t)(cPtr - cStr));
		dstr_append(&result, cTo);
		cStr = cPtr + strlen(cFrom);
	}
	dstr_append(&result, cStr);

	return result;
}

static dstr string_replace(const char *cStr, const char *cFrom, const char *cTo)
{
	dstr result;
	const char *cPtr;

	dstr_init(&result);
	while ((cPtr = strstr(cStr, cFrom)) != NULL) {
		if (cPtr - cStr > 0)
			dstr_append_n(&result, cStr, (size_t)(cPtr - cStr));
		dstr_append(&result, cTo);
		cStr = cPtr + strlen(cFrom);
	}
	dstr_append(&result, cStr);

	return result;
}

static dstr html_entities_encode(const char *cHtml)
{
	dstr a = string_replace(cHtml, "&", "&amp;");
	dstr b = string_replace(a.data, "%", "&#37;"); dstr_free(&a);
	dstr c = string_replace(b.data, "<", "&lt;"); dstr_free(&b);
	dstr d = string_replace(c.data, ">", "&gt;"); dstr_free(&c);
	dstr e = string_replace(d.data, "\"", "&quot;"); dstr_free(&d);
	return e;
}

static dstr string_format(const char *fmt_str, ...)
{
	int final_n, n = ((int)strlen(fmt_str)) * 2;
	char *formatted = NULL;
	dstr result;
	va_list ap;

	if (n < 16)
		n = 16;

	for (;;) {
		formatted = realloc(formatted, (size_t)n);
		va_start(ap, fmt_str);
		final_n = vsnprintf(formatted, (size_t)n, fmt_str, ap);
		va_end(ap);
		if (final_n < 0 || final_n >= n)
			n += abs(final_n - n + 1);
		else
			break;
	}

	dstr_init(&result);
	dstr_append(&result, formatted);
	free(formatted);

	return result;
}

static size_t count_char(const char *s, char c)
{
	size_t n = 0;
	for (; *s; s++)
		if (*s == c)
			n++;
	return n;
}

int main(void)
{
	const char *cQueryString = getenv("QUERY_STRING");
	const char *cServerName = getenv("SERVER_NAME");
	dstr_vec vsQueryString, vsQueryLine;
	dstr sSearchBox, sHTML, sLocateHTML, sCaseSensitiveHTML, sSearchBoxHTML, sWarningHTML;
	int bCaseSensitive = 0;
	int bUpdateDB = 0;
	size_t i;

	dstr_vec_init(&vsQueryString);
	dstr_vec_init(&vsQueryLine);
	dstr_init(&sSearchBox);
	dstr_init(&sCaseSensitiveHTML);
	dstr_init(&sSearchBoxHTML);
	dstr_init(&sWarningHTML);
	dstr_init(&sLocateHTML);
	sHTML = file_to_string(FIND_FILE_HTML);

	fputs(BASE_HEADER, stdout);

	if (cQueryString == NULL)
		goto end;

	string_split(cQueryString, "&", &vsQueryString, 1);

	for (i = 0; i < vsQueryString.count; i++) {
		dstr_vec_clear(&vsQueryLine);
		string_split(vsQueryString.items[i].data, "=", &vsQueryLine, 1);
		if (vsQueryLine.count == 2) {
			if (strcmp(vsQueryLine.items[0].data, "searchbox") == 0) {
				dstr_free(&sSearchBox);
				sSearchBox = url_decode(vsQueryLine.items[1].data);
			} else if (strcmp(vsQueryLine.items[0].data, "caseSensitive") == 0) {
				if (strcmp(vsQueryLine.items[1].data, "on") == 0)
					bCaseSensitive = 1;
			} else if (strcmp(vsQueryLine.items[0].data, "updateDB") == 0) {
				if (strcmp(vsQueryLine.items[1].data, "on") == 0)
					bUpdateDB = 1;
			}
		}
	}

	if (bUpdateDB) {
		dstr tmp = exec_with_output(CMD_UPDATEDB);
		dstr_free(&tmp);
	}

	if (sSearchBox.len > 0) {
		dstr cmd = string_format("%s -l 500 -q %s \"%s\"", CMD_LOCATE,
					  bCaseSensitive ? "" : "-i", sSearchBox.data);
		dstr_free(&sLocateHTML);
		sLocateHTML = exec_with_output(cmd.data);
		dstr_free(&cmd);

		if (count_char(sLocateHTML.data, '\n') > 498)
			dstr_append(&sWarningHTML, WARNING_HTML);

		if (sLocateHTML.len > 0 && sLocateHTML.data[sLocateHTML.len - 1] == '\n')
			sLocateHTML.data[--sLocateHTML.len] = '\0';

		{
			dstr enc = html_entities_encode(sLocateHTML.data);
			dstr replaced = string_replace(enc.data, "\n", "</li><li>");
			dstr_free(&enc);
			dstr_free(&sLocateHTML);
			sLocateHTML = replaced;
		}
		{
			dstr withTags;
			dstr_init(&withTags);
			dstr_append(&withTags, "<li>");
			dstr_append(&withTags, sLocateHTML.data);
			dstr_append(&withTags, "</li>");
			dstr_free(&sLocateHTML);
			sLocateHTML = withTags;
		}
	}

	if (sSearchBox.len > 0) {
		dstr enc = html_entities_encode(sSearchBox.data);
		dstr_free(&sSearchBoxHTML);
		sSearchBoxHTML = string_format("value=\"%s\"", enc.data);
		dstr_free(&enc);
	}

	if (bCaseSensitive)
		dstr_append(&sCaseSensitiveHTML, "checked");

end:
	if (cServerName) {
		dstr tmp = string_replace_once(sHTML.data, REP_STRING_HOSTNAME, cServerName);
		dstr_free(&sHTML);
		sHTML = tmp;
	}
	{
		dstr tmp = string_replace_once(sHTML.data, REP_STRING_CASESENSITIVECHECKED, sCaseSensitiveHTML.data);
		dstr_free(&sHTML);
		sHTML = tmp;
	}
	{
		dstr tmp = string_replace_once(sHTML.data, REP_STRING_SEARCHBOXVALUE, sSearchBoxHTML.data);
		dstr_free(&sHTML);
		sHTML = tmp;
	}
	{
		dstr tmp = string_replace_once(sHTML.data, REP_STRING_WARNING, sWarningHTML.data);
		dstr_free(&sHTML);
		sHTML = tmp;
	}
	{
		dstr tmp = string_replace_once(sHTML.data, REP_STRING_RESULTSLIST, sLocateHTML.data);
		dstr_free(&sHTML);
		sHTML = tmp;
	}

	fputs(sHTML.data, stdout);

	dstr_free(&sHTML);
	dstr_free(&sSearchBox);
	dstr_free(&sLocateHTML);
	dstr_free(&sCaseSensitiveHTML);
	dstr_free(&sSearchBoxHTML);
	dstr_free(&sWarningHTML);
	dstr_vec_free(&vsQueryLine);
	dstr_vec_free(&vsQueryString);

	return 0;
}
