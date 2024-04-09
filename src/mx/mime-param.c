/*@ S-nail - a mail user agent derived from Berkeley Mail.
 *@ Implementation of mime-param.h.
 *@ TODO even without 2231 we need "" quotes only for specials/space!! REVISE!
 *@ TODO (Though it seems some mailers have problems without, especially boundary param?)
 *@ TODO this should be rewritten as such; reread RFCs first ;>
 *@ TODO Ie, param_create()'s clean_is_ascii argument could still use RFC 2231!!
 *@ TODO - even without 2231 we need "" quotes only for specials/space!! REVISE!
 *@ TODO   (Though it seems some mailers have problems without, especially boundary param?)
 *@ TODO - this should be rewritten as such; reread RFCs first ;>
 *@ TODO   Ie, param_create()'s clean_is_ascii argument could still use RFC 2231!!
 *@ TODO - param_create() should return a list, or even (a list of) objects
 *
 * Copyright (c) 2016 - 2026 Steffen Nurpmeso <steffen@sdaoden.eu>.
 * SPDX-License-Identifier: ISC
 *
 * Permission to use, copy, modify, and/or distribute this software for any
 * purpose with or without fee is hereby granted, provided that the above
 * copyright notice and this permission notice appear in all copies.
 *
 * THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES
 * WITH REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED WARRANTIES OF
 * MERCHANTABILITY AND FITNESS. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR
 * ANY SPECIAL, DIRECT, INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES
 * WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS, WHETHER IN AN
 * ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF
 * OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.
 */
#define su_FILE mime_param
#define mx_SOURCE
#define mx_SOURCE_MIME_PARAM

#ifndef mx_HAVE_AMALGAMATION
# include "mx/nail.h"
#endif

#include <su/cs.h>
#include <su/icodec.h>
#include <su/mem.h>
#include <su/mem-bag.h>

#include "mx/iconv.h"
#include "mx/mime-old.h"
#include "mx/mime-probe.h"
#include "mx/okeys.h"
#include "mx/random.h"

#include "mx/mime-param.h"
/*#define NYDPROF_ENABLE*/
/*#define NYD_ENABLE*/
/*#define NYD2_ENABLE*/
#include "su/code-in.h"

struct a_mpm_rfc2231_joiner{
	u32 rj_len; /* of useful data in .rj_dat */
	u32 rj_val_off; /* Start of value data therein */
	u32 rj_cs_len; /* Length of charset part */
	boole rj_is_enc; /* Is percent encoded */
	u8 rj__pad[7];
	char const *rj_dat;
};

struct a_mpm_builder{
	struct a_mpm_builder *mpb_next;
	struct str *mpb_result;
	u32 mpb_level; /* of recursion (<-> continuation number) */
	u32 mpb_name_len; /* of the parameter .mpb_name */
	u32 mpb_value_len; /* of remaining value */
	u32 mpb_csx_len; /* longer of .mpb_cs[78] (IFF in outermost level) TODO yet only cs8 */
	u32 mpb_buf_len; /* Usable result of this level in .mpb_buf */
	boole mpb_is_enc; /* Level requires encoding.. */
	/*boole mpb_is_8bit__TODO; *//* ..and 8-bit charset *//* TODO */
	boole mpb_is_quote; /* ..*instead* (secondary test) requires quoting */
	boole mpb_is_utf8; /* .mpb_cs8 is UTF-8 */
	s8 mpb_rv;
	char const *mpb_name;
	char const *mpb_value; /* Remains of, once the level was entered */
	char const *mpb_cs8; /* 8-bit charset */
	/*char const *mpb_cs7;*/ /* 7-bit charset */
	char *mpb_buf; /* LOFI_ALLOC() */
};

/* RFC 2045, 5.1.:
 *	parameter := attribute "=" value
 *	attribute := token # case-insensitive
 *	value := token / quoted-string
 *	token := 1*<any (US-ASCII) CHAR except SPACE, CTLs, or tspecials>
 *	tspecials := "(" / ")" / "<" / ">" / "@" /
 *			"," / ";" / ":" / "\" / <">
 *			"/" / "[" / "]" / "?" / "=" # only in quoted-string
 *
 * quoted-string comes from RFC 822/2822/5322:
 *	# Printable US-ASCII characters not including "\" or the quote character
 *	qtext = %d33 / %d35-91 / %d93-126 / obs-qtext
 *	qcontent = qtext / quoted-pair
 *	quoted-string = [CFWS] DQUOTE *([FWS] qcontent) [FWS] DQUOTE [CFWS]
 *	quoted-pair = ("\" (VCHAR / WSP)) / obs-qp
 *
 * WSP is defined as
 *	space (SP, ASCII value 32) and horizontal tab (HTAB, ASCII value 9) characters (together known as the white
 *	space characters, WSP)
 *
 * VCHAR is from RFC 5234:
 *	VCHAR = %x21-7E # visible (printing) characters
 *
 * RFC 2231, 7. changes the RFC 2045 above:
 *	parameter := regular-parameter / extended-parameter
 *	regular-parameter := regular-parameter-name "=" value
 *	regular-parameter-name := attribute [section]
 *	attribute := 1*attribute-char
 *	attribute-char := <any (US-ASCII) CHAR except SPACE, CTLs, "*", "'", "%", or tspecials>
 *	section := initial-section / other-sections
 *	initial-section := "*0"
 *	other-sections := "*" ("1" / "2" / "3" / "4" / "5" / "6" / "7" / "8" / "9") *DIGIT)
 *	extended-parameter := (extended-initial-name "=" extended-value) /
 *			(extended-other-names "=" extended-other-values)
 *	extended-initial-name := attribute [initial-section] "*"
 *	extended-other-names := attribute other-sections "*"
 *	extended-initial-value := [charset] "'" [language] "'" extended-other-values
 *	extended-other-values := *(ext-octet / attribute-char)
 *	ext-octet := "%" 2(DIGIT / "A" / "B" / "C" / "D" / "E" / "F")
 *	charset := <registered character set name>
 *	language := <registered language tag [RFC-1766]> */
/*
 *for(i = 0; i <= 0x7f; ++i)
 *	printf("%2d,%c",
 *		((
 *			(i == ' ' || i == '\t') ||
 *			(i == '*' || i == '\'' || i == '%') ||
 *			(i == '(' || i == ')' || i == '<' || i == '>' || i == '@' ||
 *			   i == ',' || i == ';' || i == ':' || i == '\\' || i == '"' ||
 *			   i == '/' || i == '[' || i == ']' || i == '?' || i == '=')
 *		) ? 1 : (iscntrl(i) ? -1 : 0)
 *		), ((i + 1) % 16 ? ' ' : '\n'));
 */
static boole const a_mpm_rfc2231_value_tab[] = {
	-1, -1, -1, -1, -1, -1, -1, -1, -1,  1, -1, -1, -1, -1, -1, -1,
	-1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1,
	 1,  0,  1,  0,  0,  1,  0,  1,  1,  1,  1,  0,  1,  0,  0,  1,
	 0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  1,  1,  1,  1,  1,  1,
	 1,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,
	 0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  1,  1,  1,  0,  0,
	 0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,
	 0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0, -1,
};

/* In a headerbody, at a "param=XY" we are not interested in, skip over the entire construct, return pointer to the
 * first byte thereafter or to NUL */
static char const *a_mpm_skip(char const *hbp);

/* Trim value, which points to after the "name[RFC 2231 stuff]=".
 * On successful return (1,-1; -1 is returned if the value was quoted via double quotation marks) a set end_or_nil
 * points to after the value and any possible separator and result->s is the AUTO_ALLOC()d normalized value */
static s8 a_mpm_value_trim(struct str *result, char const *start, char const **end_or_nil);

/* mime_param_get() found the desired parameter but it seems to use RFC 2231 extended syntax: perform full RFC 2231
 * parsing starting at this point.  Note that _join() returns is-error */
static char *a_mpm_rfc2231_param_parse(char const *param, uz plen, char const *hbp);
static boole a_mpm__rfc2231_join(struct a_mpm_rfc2231_joiner **array, uz atop, char **result, char const **emsg);

/* Recursive parameter builder.
 * Prepares a portion of output in self->mpb_buf; once >mpb_value is worked completely the deepmost level joins the
 * result into >mpb_result and unrolls the stack. */
static void a_mpm_create(struct a_mpm_builder *self);
static void a_mpm__join(struct a_mpm_builder *head);

static char const *
a_mpm_skip(char const *hbp){
	char co, cn;
	NYD2_IN;

	/* Skip over parameter name - note we may have skipped over an entire parameter name and thus point to a "=";
	 * i haven't yet truly checked against MIME RFCs, just test for ";" in the meanwhile XXX */
	while((cn = *hbp) != '\0' && cn != '=' && cn != ';')
		++hbp;
	if(cn == '\0')
		goto jleave;
	++hbp;
	if(cn == ';')
		goto jleave;

	while(su_cs_is_white((cn = *hbp))) /* XXX */
		++hbp;
	if(cn == '\0')
		goto jleave;

	if(cn == '"'){
		co = '\0';
		while((cn = *++hbp) != '\0' && (cn != '"' || co == '\\'))
			co = (co == '\\') ? '\0' : cn;
		if(cn != '\0' && (cn = *++hbp) == ';')
			++hbp;
	}else{
		for(;; cn = *++hbp)
			if(cn == '\0' || cn == ';' || su_cs_is_white(cn))
				break;
		if(cn != '\0')
			++hbp;
	}

jleave:
	NYD2_OU;
	return hbp;
}

static s8
a_mpm_value_trim(struct str *result, char const *start, char const **end_or_nil){
	char const *e;
	char co, cn;
	uz i;
	s8 rv;
	NYD2_IN;

	while(su_cs_is_white(*start)) /* XXX? */
		++start;

	if(*start == '"'){
		for(co = '\0', e = ++start;; ++e)
			if((cn = *e) == '\0')
				goto jerr;
			else if(cn == '"' && co != '\\')
				break;
			else if(cn == '\\' && co == '\\')
				co = '\0';
			else
				co = cn;
		i = P2UZ(e++ - start);
		rv = TRUM1;
	}else{
		for(e = start; (cn = *e) != '\0' && !su_cs_is_white(cn) && cn != ';'; ++e){
		}
		i = P2UZ(e - start);
		rv = TRU1;
	}

	result->s = su_AUTO_ALLOC(i +1);

	if(rv > 0){
		su_mem_copy(result->s, start, result->l = i);
		result->s[i] = '\0';
	}else{
		uz j;
		char *cp;

		for(j = 0, cp = result->s, co = '\0'; i-- > 0; co = cn){
			cn = *start++;
			if(cn != '\\' || co == '\\'){
				cp[j++] = cn;
				if(cn == '\\')
					cn = '\0';
			}
		}
		cp[j] = '\0';

		result->s = cp;
		result->l = j;
	}

	if(end_or_nil != NIL){
		while(*e != '\0' && *e == ';')
			++e;
		*end_or_nil = e;
	}

jleave:
	NYD2_OU;
	return rv;
jerr:
	rv = FAL0;
	goto jleave;
}

static char *
a_mpm_rfc2231_param_parse(char const *param, uz plen, char const *hbp){
	/* TODO Do it for real and unite with mime_param_get() */
	struct str xval;
	uz atop, i;
	struct a_mpm_rfc2231_joiner **array, *np;
	char const *emsg, *hbp_base, *cp;
	char *rv, *eptr, c, nobuf[32];
	boole errors;
	void *lofi_snap;
	NYD2_IN;

	/* Got called by mime_param_get() after a param name match that involved "*", so jump to the matching code */
	lofi_snap = su_mem_bag_lofi_snap_create(su_MEM_BAG_SELF);
	errors = FAL0;
	rv = NIL;
	emsg = NIL;
	hbp_base = hbp;
	array = NIL;
	atop = 0;

	goto jumpin;
	for(; *hbp != '\0'; hbp_base = hbp){
		while(su_cs_is_white(*hbp))
			++hbp;

		if(!su_cs_cmp_case_n(hbp, param, plen)){
			hbp += plen;
			while(su_cs_is_white(*hbp))
				++hbp;
			if(*hbp++ != '*'){
				emsg = N_("expected asterisk *");
				goto jerr;
			}

			/* RFC 2231 extensions: "NAME[*DIGITS][*]=", where "*DIGITS" indicates parameter continuation
			 * and the lone asterisk "*" percent encoded values -- if encoding is used the "*0" or lone
			 * parameter value MUST be encoded and start with a "CHARSET'LANGUAGE'" construct, where both
			 * of CHARSET and LANGUAGE are optional (we do effectively generate error if CHARSET is missing
			 * though).  Continuations may not use that "C'L'" construct, but be tolerant and ignore those.
			 * Also encoded and non-encoded continuations may occur, i.e., perform percent en-/decoding
			 * only as necessary.  Continuations may occur in any order */
			/* xxx RFC 2231 parsing ignores language tags */
jumpin:
			for(cp = hbp; su_cs_is_digit(*cp); ++cp){
			}

			i = P2UZ(cp - hbp);
			if(i != 0){
				if(i >= sizeof(nobuf)){
					emsg = N_("too many digits to form a valid number");
					goto jerr;
				}else if((c = *cp) != '=' && c != '*'){
					emsg = N_("expected = or * after leading digits");
					goto jerr;
				}
				su_mem_copy(nobuf, hbp, i);
				nobuf[i] = '\0';

				if((su_idec_uz_cp(&i, nobuf, 10, NIL) & (su_IDEC_STATE_EMASK | su_IDEC_STATE_REMAINS)
						) || i >= MIME_PARAM_RFC2231_LIMIT){
					emsg = N_("invalid continuation sequence number");
					goto jerr;
				}
				hbp = ++cp;

				/* Value encoded? */
				if(c == '*'){
					if(*hbp++ != '=')
						goto jeeqaaster;
				}else if(c != '='){
jeeqaaster:
					emsg = N_("expected = after asterisk *");
					goto jerr;
				}
			}else{
				/* In continuation mode that is an error, however */
				if(array != NIL){
					emsg = N_("missing continuation sequence number");
					goto jerr;
				}
				/* Parameter value is encoded, may define encoding */
				c = '*';
				if(*cp != '=')
					goto jeeqaaster;
				hbp = ++cp;
				i = 0;
			}

			if(array == NIL)
				array = su_LOFI_TCALLOC(struct a_mpm_rfc2231_joiner*, MIME_PARAM_RFC2231_LIMIT);

			np = su_LOFI_ALLOC(sizeof *np);
			np->rj_is_enc = (c == '*');
			np->rj_val_off = np->rj_cs_len = 0;

			if(LIKELY(array[i] == NIL)){
				array[i] = np;
				atop = MAX(atop, i);
			}else{
				if(!errors)
					emsg = N_("duplicate sequence number");
				errors |= TRU1;
			}

			switch(a_mpm_value_trim(&xval, hbp, &cp)){
			default:
				emsg = (c == '*') ? N_("invalid value encoding")/* XXX fake */
						: N_("faulty value - missing closing quotation mark \"?");
				goto jerr;
			case -1:
				/*
				 *if(np->is_enc && su_mem_find(np->dat, '\'', i) != NIL){
					* XXX emsg = N_("character set info not allowed here");
					* XXX goto jerr;	<-> without PO_D_V, then *
				 *}*/
				 np->rj_is_enc = FAL0; /* Silently ignore */
				 FALLTHRU
			case 1:
				if(xval.l >= U32_MAX){
					emsg = N_("parameter value too long");
					goto jerr;
				}
				np->rj_len = S(u32,xval.l);
				np->rj_dat = xval.s;
				break;
			}

			/* Watch out for character set and language info */
			if(np->rj_is_enc && (eptr = su_mem_find(xval.s, '\'', xval.l)) != NIL){
				np->rj_cs_len = P2UZ(eptr - xval.s);
				if((eptr = su_mem_find(&eptr[1], '\'', xval.l - np->rj_cs_len - 1)) == NIL){
					emsg = N_("faulty parameter extension");
					goto jerr;
				}
				np->rj_val_off = P2UZ(++eptr - xval.s);
			}

			hbp = cp;
		}else
			hbp = a_mpm_skip(hbp);
	}
	ASSERT(array != NIL);

	errors |= a_mpm__rfc2231_join(array, atop, &rv, &emsg);
	if(errors /*&& (n_poption & n_PO_D_V)*/){
		/* TODO should set global flags so that at the end of an operation
		 * TODO (for a message) a summary can be printed: faulty MIME, xy */
		if(emsg == NIL)
			emsg = N_("multiple causes");
		n_err(_("Message had RFC 2231 MIME errors: %s\n"), V_(emsg));
	}

jleave:
	su_mem_bag_lofi_snap_gut(su_MEM_BAG_SELF, lofi_snap);

	NYD2_OU;
	return rv;
jerr:
	ASSERT(emsg != NIL && rv == NIL);
	n_err(_("Faulty RFC 2231 MIME parameter value: %s: %s\n   Near: %s\n"), param, V_(emsg), hbp_base);
	goto jleave;
}

static boole
a_mpm__rfc2231_join(struct a_mpm_rfc2231_joiner **array, uz atop, char **result, char const **emsg){
	enum a_flags{
		a_NONE = 0,
		a_HAVE_ENC = 1u<<0,
		a_HAVE_ICONV = 1u<<1,
		a_SEEN_ANY = 1u<<2,
		a_ERRORS = 1u<<3
	};

	struct str sin, sou; /* TODO use real string as sou (builder) */
	char const *cp;
#ifdef mx_HAVE_ICONV
	iconv_t fhicd;
#endif
	uz off, no, i;
	struct a_mpm_rfc2231_joiner *np;
	BITENUM(u32,a_flags) f;
	NYD2_IN;

	f = (*emsg == NIL) ? a_NONE : a_ERRORS;
	UNINIT(np, NIL);

	for(off = 0; off <= atop; ++off)
		if((np = array[off]) != NIL)
			break;
	if(off != 0){
		if(!(f & a_ERRORS))
			*emsg = N_("first parameter value chunk number is not 0");
		f |= a_ERRORS;
	}

#ifdef mx_HAVE_ICONV
	UNINIT(fhicd, R(iconv_t,-1));

	if(np->rj_is_enc && !ok_blook(iconv_disable)){
		f |= a_HAVE_ENC;
		if(np->rj_cs_len == 0){
			/* It is an error if the character set is not set, the language alone cannot convert
			 * characters, let aside that we don't use it at all */
			if(!(f & a_ERRORS))
				*emsg = N_("invalidi: missing character set\n");
			f |= a_ERRORS;
		}else{
			char const *tcs;

			tcs = ok_vlook(ttycharset);
			cp = n_iconv_norm_name(savestrbuf(np->rj_dat, np->rj_cs_len), TRU1);
			/* XXX In mime.c we do iconv'ert anyway to catch errors? */
			if(su_cs_cmp(tcs, cp)){
				if((fhicd = n_iconv_open(tcs, cp)) != R(iconv_t,-1))
					f |= a_HAVE_ICONV;
				else{
					if(!(f & a_ERRORS))
						*emsg = N_("necessary character set conversion missing");
					f |= a_ERRORS;
				}
			}
		}
	}
#endif /* mx_HAVE_ICONV */

	for(sou.s = NIL, sou.l = 0, no = off; np != NIL;){
		if(off != no++){
			if(!(f & a_ERRORS))
				*emsg = N_("parameter value chunks are not contiguous");
			f |= a_ERRORS;
		}

		/* RFC 2231 allows such info only in first continuation, and MUSTs the first to be encoded, then */
		if(/*np->rj_is_enc &&*/ np->rj_val_off > 0 && (f & (a_HAVE_ENC | a_SEEN_ANY)) != a_HAVE_ENC){
			if(!(f & a_ERRORS))
				*emsg = N_("invalid redundant charset/language ignored");
			f |= a_ERRORS;
		}
		f |= a_SEEN_ANY;

		i = np->rj_len - np->rj_val_off;
		if(!np->rj_is_enc)
			n_str_add_buf(&sou, np->rj_dat + np->rj_val_off, i);
		else{
			/* Perform percent decoding */
			sin.s = su_LOFI_ALLOC(i +1);
			sin.l = 0;

			for(cp = &np->rj_dat[np->rj_val_off]; i > 0;){
				char c;

				if((c = *cp++) == '%'){
					s32 cc;

					if(i < 3 || (cc = n_c_from_hex_base16(cp)) < 0){
						if(!(f & a_ERRORS))
							*emsg = N_("invalid percent encoded sequence");
						f |= a_ERRORS;
						goto jhex_putc;
					}
					sin.s[sin.l++] = S(char,cc);
					cp += 2;
					i -= 3;
				}else{
jhex_putc:
					sin.s[sin.l++] = c;
					--i;
				}
			}
			sin.s[sin.l] = '\0';

			n_str_add_buf(&sou, sin.s, sin.l);

			su_LOFI_FREE(sin.s);
		}

		for(np = NIL; ++off <= atop;)
			if((np = array[off]) != NIL)
				break;
	}

	/* And add character set conversion on top as necessary.  RFC 2231 is pragmatic: encode only mentions percent
	 * encoding and the character set for the entire string ("[no] facility for using more than one character set
	 * or language"), therefore "continuations may contain a mixture of encoded and unencoded segments" applies to
	 * a contiguous string of a single character set that has been torn in pieces due to space restrictions, and it
	 * happened that some pieces did not need to be percent encoded.
	 *
	 * _In particular_ it therefore does not repeat the RFC 2047 paradigm that encoded-words-are-atomic, meaning
	 * that a single character-set conversion run over the final, joined, partially percent-decoded value should be
	 * sufficient */
#ifdef mx_HAVE_ICONV
	if(sou.l > 0 && (f & a_HAVE_ICONV)){
		ASSERT(!ok_blook(iconv_disable));
		sin.s = NIL;
		sin.l = 0;
		if(n_iconv_str(fhicd, ((n_pstate & n_PS_UNICODE) ? n_ICONV_UNIDEFAULT : n_ICONV_DEFAULT),
					&sin, &sou, NIL) != 0){
			if(!(f & a_ERRORS)) /* XXX will not be reported with _UNIDFEFAULT */
				*emsg = N_("character set conversion failed");
			f |= a_ERRORS;
		}
		su_FREE(sou.s);
		sou = sin;

		n_iconv_close(fhicd);
	}
#endif

	i = sou.l +1;
	su_mem_copy(*result = su_AUTO_ALLOC(i), (i == 1 ? su_empty : sou.s), i);

	if(sou.s != NIL)
		su_FREE(sou.s);

	NYD2_OU;
	return ((f & a_ERRORS) != 0);
}

static void
a_mpm_create(struct a_mpm_builder *self){
#define a_BUF_LEN MIN(MIME_LINELEN_MAX >> 1, MIME_LINELEN * 2)

	enum a_flags{
		a_NONE = 0,
		a_ISENC = 1u<<0,
		a_QUOTE = 1u<<1,
		a_HADRAW = 1u<<2,
		a_RAW = 1u<<3
	};
	/* Do not use MIME_LINELEN_(MAX|LIMIT) buffer sizes: normally we will not exceed plain MIME_LINELEN, so
	 * that this would be a factor 10 wastage.  On the other hand we may excess _LINELEN to avoid breaking up
	 * possible multibyte sequences until a_BUF_LEN is reached, but since we (a) do not support stateful
	 * encodings and (b) will try to synchronize on UTF-8 this problem is scarce, possibly even artificial */
	char *bp, *bp_max, *bp_xmax, *bp_lanoenc;
	char const *vb, *vb_lanoenc;
	uz vl;
	BITENUM(u32,a_flags) f;
	NYD2_IN;
	LCTA(a_BUF_LEN >= MIME_LINELEN * 2, "Buffer to small for operation");

jrestart:
	self->mpb_buf = su_LOFI_ALLOC(a_BUF_LEN);
	f = self->mpb_is_enc ? a_ISENC : a_NONE;
jneed_enc:
	bp = bp_lanoenc = self->mpb_buf;
	self->mpb_buf_len = 0;
	self->mpb_is_enc = ((f & a_ISENC) != 0);
	self->mpb_is_quote = ((f & a_QUOTE) != 0); /* (only secondary tested, after .mpb_is_enc) */
	vb_lanoenc = vb = self->mpb_value;
	vl = self->mpb_value_len;

	/* Configure bp_max to fit in SHOULD, bp_xmax to extent */
	bp_max = &self->mpb_buf[MIME_LINELEN] -
			(1 + self->mpb_name_len + sizeof("*" STRING(MIME_PARAM_RFC2231_LIMIT) "*='';") -1 + 2);
	bp_xmax = &self->mpb_buf[a_BUF_LEN] -
			(1 + self->mpb_name_len + sizeof("*" STRING(MIME_PARAM_RFC2231_LIMIT) "*='';") -1 + 2);

	if((f & a_ISENC) && self->mpb_level == 0){
		bp_max -= self->mpb_csx_len;
		bp_xmax -= self->mpb_csx_len;
	}
	if(PCMP(bp_max, <=, &self->mpb_buf[sizeof("Hunky Dory")])){
		DVLDBG( n_alert("a_mpm_create(): Hunky Dory!"); )
		bp_max = &self->mpb_buf[MIME_LINELEN >> 1]; /* And then it is SHOULD, anyway */
	}
	ASSERT(PCMP(&bp_max[4 * 3], <=, bp_xmax)); /* UTF-8 extra pad, below */

	for(f &= a_ISENC; vl > 0;){
		boole is8, rfcvt;
		union {char c; u8 uc;} u;

		u.c = *vb;
		is8 = (u.uc > 0x7F);
		if(LIKELY(!is8)){
			rfcvt = a_mpm_rfc2231_value_tab[u.uc];
			/*f |= a_RAW;*/
		}else{
			UNINIT(rfcvt, 0);
			/*f &= ~a_RAW;*/
		}
		f |= a_RAW;

		if(!(f & a_ISENC)){
			if(UNLIKELY(is8 || rfcvt == -1)){ /* XXX reject _is_cntrl? */
				/* We need to percent encode this character, possibly changing overall strategy, but
				 * anyway the one of this level, possibly rendering invalid any output byte we yet have
				 * produced here.  Instead of throwing away that work just recurse if some fancy magic
				 * condition is true */
				/* *However*, many tested MUAs fail to deal with parameters that are split across "too
				 * many" fields, including ones that misread RFC 2231 to allow only one digit, i.e.,
				 * a maximum of ten.  (Plain wrong, but that will not help their users) */
				if(P2UZ(bp - self->mpb_buf) > /*10 (strawberry) COMPAT*/MIME_LINELEN>>1)
					goto jrecurse;
				f |= a_ISENC;
				goto jneed_enc;
			}

			if(rfcvt == 1){
				f |= a_QUOTE;
				if(u.uc == '"' || u.uc == '\\'){
					f ^= a_RAW;
					bp[0] = '\\';
					bp[1] = u.c;
					bp += 2;
				}
			}else
				ASSERT(u.uc != '"' && u.uc != '\\');
		}else if(is8){
jpercent:
			f ^= a_RAW;
			bp[0] = '%';
			n_c_to_hex_base16(bp + 1, u.c);
			bp += 3;
		}else switch(rfcvt){
		case 0: break;
		case 1: goto jpercent;
		default:
			/*if (n_poption & n_PO_D_V)*/
				n_err(_("%s: invalid parameter value\n"), self->mpb_name);
			goto jleave;
		}

		++vb;
		--vl;
		if(f & a_RAW){
			f |= a_HADRAW;
			vb_lanoenc = vb;
			*bp++ = u.c;
			bp_lanoenc = bp;
		}

		/* If all available space has been consumed we must split.  Due to compatibility reasons we must take
		 * care not to break up multibyte sequences -- even though RFC 2231 rather implies that the split value
		 * should be joined (after percent encoded fields have been percent decoded) and the resulting string
		 * be treated in the specified character set / language, MUAs have been seen which apply the RFC 2047
		 * encoded-words-are-atomic even to RFC 2231 values, even if stateful encodings cannot truly be
		 * supported like that?!..
		 *
		 * So split at 7-bit character if we have seen any and the wastage is not too large; recall that we
		 * need to keep the overall number of P=V values as low as possible due to compatibility reasons.  If
		 * we have not seen any plain bytes be laxe and realize that bp_max reflects SHOULD lines, and try to
		 * extend this as long as possible.  However, with UTF-8, try backward synchronize on sequence start */
		if(bp <= bp_max)
			continue;

		if((f & a_HADRAW) && (PCMP(bp - bp_lanoenc, <=, bp_lanoenc - self->mpb_buf) ||
				(!self->mpb_is_utf8 && P2UZ(bp_lanoenc - self->mpb_buf) >= (MIME_LINELEN >> 2)))){
			bp = bp_lanoenc;
			vl += P2UZ(vb - vb_lanoenc);
			vb = vb_lanoenc;
			goto jrecurse;
		}

		if(self->mpb_is_utf8 && (S(u8,vb[-1]) & 0xC0) != 0x80){
			bp -= 3;
			--vb;
			++vl;
			goto jrecurse;
		}

		if(bp <= bp_xmax)
			continue;
		/* (Shit.) */
		goto jrecurse;
	}

	/* That level made the great and completed encoding.	Build result */
	self->mpb_is_enc = ((f & a_ISENC) != 0);
	self->mpb_is_quote = ((f & a_QUOTE) != 0);
	self->mpb_buf_len = P2UZ(bp - self->mpb_buf);
	a_mpm__join(self);

jleave:
	NYD2_OU;
	return;

	/* Need to recurse */
jrecurse:
	if(self->mpb_level == MIME_PARAM_RFC2231_LIMIT){
		/*if (n_poption & n_PO_D_V)*/
			n_err(_("Message RFC 2231 parameters nested too deeply!\n"));
		goto jleave;
	}else{
		struct a_mpm_builder *next;

		self->mpb_is_enc = ((f & a_ISENC) != 0);
		self->mpb_buf_len = P2UZ(bp - self->mpb_buf);

		next = su_LOFI_TCALLOC(struct a_mpm_builder, 1);
		next->mpb_next = self;
		next->mpb_level = self->mpb_level + 1;
		next->mpb_name_len = self->mpb_name_len;
		next->mpb_value_len = vl;
		next->mpb_is_utf8 = self->mpb_is_utf8;
		next->mpb_name = self->mpb_name;
		next->mpb_value = vb;
		self = next;
		goto jrestart;
	}
#undef a_BUF_LEN
}

static void
a_mpm__join(struct a_mpm_builder *head){
	enum a_flags{
		a_NONE = 0,
		a_ISENC_START = 1u<<0,
		a_ISQUOTE = 1u<<1,
		a_ISCONT = 1u<<2
	};

	char *cp, nobuf[16];
	struct str *result;
	struct a_mpm_builder *np;
	uz i, ll;  ASSERT_INJ( uz len_max; )
	BITENUM(u32,a_flags) f;
	NYD2_IN;

	f = a_NONE;

	/* Traverse the stack upwards to find out result length (worst case).  Reverse the list while doing so */
	for(i = 0, np = head, head = NIL; np != NIL;){
		struct a_mpm_builder *tmp;

		i += np->mpb_buf_len + np->mpb_name_len + sizeof(" *" STRING(MIME_PARAM_RFC2231_LIMIT) "*=\"\";\n") -1;
		if(np->mpb_is_enc)
			f |= a_ISENC_START;

		tmp = np->mpb_next;
		np->mpb_next = head;
		head = np;
		np = tmp;
	}
	if(f & a_ISENC_START)
		i += head->mpb_csx_len; /* sizeof("''") -1 covered by \"\" above */
	ASSERT_INJ( len_max = i; )
	head->mpb_rv = TRU1;

	result = head->mpb_result;
	if(head->mpb_next != NIL)
		f |= a_ISCONT;
	cp = result->s = su_AUTO_ALLOC(i +1);

	for(ll = 0, np = head;;){
		/* Name part */
		su_mem_copy(cp, np->mpb_name, i = np->mpb_name_len);
		cp += i;
		ll += i;

		if(f & a_ISCONT){
			char *cpo, *nop;
			u32 noi;

			noi = np->mpb_level;
			cpo = cp;
			nop = &nobuf[sizeof(nobuf)];

			*--nop = '\0';
			do
				*--nop = "0123456789"[noi % 10]; /* xxx inline atoi */
			while((noi /= 10) != 0);

			*cp++ = '*';
			while(*nop != '\0')
				*cp++ = *nop++;

			ll += P2UZ(cp - cpo);
		}

		if((f & a_ISENC_START) || np->mpb_is_enc){
			*cp++ = '*';
			++ll;
		}
		*cp++ = '=';
		++ll;

		/* Value part */
		if(f & a_ISENC_START){
			f ^= a_ISENC_START;
			su_mem_copy(cp, np->mpb_cs8, i = np->mpb_csx_len);
			cp += i;
			cp[0] = '\'';
			cp[1] = '\'';
			cp += 2;
			ll += i + 2;
		}else if(!np->mpb_is_enc /*TODO <> PARAM_QUOTE && np->mpb_is_quote*/){
			f |= a_ISQUOTE;
			*cp++ = '"';
			++ll;
		}

		su_mem_copy(cp, np->mpb_buf, i = np->mpb_buf_len);
		cp += i;
		ll += i;

		if(f & a_ISQUOTE){
			f ^= a_ISQUOTE;
			*cp++ = '"';
			++ll;
		}

		if((np = np->mpb_next) == NIL)
			break;
		*cp++ = ';';
		++ll;

		i = ll;
		i += np->mpb_name_len + np->mpb_buf_len + sizeof(" *" STRING(MIME_PARAM_RFC2231_LIMIT) "*=\"\";\n") -1;
		if(i >= MIME_LINELEN){
			head->mpb_rv = TRUM1;
			*cp++ = '\n';
			ll = 0;
		}

		*cp++ = ' ';
		++ll;
	}
	*cp = '\0';
	result->l = P2UZ(cp - result->s);
	ASSERT(result->l < len_max);

	NYD2_OU;
}

char *
mx_mime_param_get(char const *param, char const *headerbody){ /* TODO rewr. */
	struct str xval;
	uz plen;
	char const *p;
	char *rv;
	NYD_IN;

	rv = NIL;
	p = headerbody;
	plen = su_cs_len(param);

	/* At the beginning of headerbody there is no parameter=value pair xxx */
	if(!su_cs_is_white(*p))
		goto jskip1st;

	for(;;){
		while(su_cs_is_white(*p))
			++p;

		if(!su_cs_cmp_case_n(p, param, plen)){
			p += plen;
			while(su_cs_is_white(*p)) /* XXX? */
				++p;

			switch(*p++){
			case '*':
				rv = a_mpm_rfc2231_param_parse(param, plen, p);
				goto jleave;
			case '=':
				if(!a_mpm_value_trim(&xval, p, NIL)){
					/* XXX LOG? */
					goto jleave;
				}
				rv = xval.s;

				/* We do have a result, but some (elder) software (S-nail <v14.8) will use RFC 2047
				 * encoded words in parameter values, too */
				/* TODO Automatically check whether the value seems to be RFC 2047
				 * TODO encwd. -- instead use *rfc2047_parameters* like mutt(1)? */
				if((p = su_cs_find(rv, "=?")) != NIL && su_cs_find(p, "?=") != NIL){
					struct str ti, to;

					ti.l = su_cs_len(ti.s = rv);
					if(!mx_mime_display_from_header(&ti, &to, (mx_MIME_DISPLAY_ICONV |
								mx_MIME_DISPLAY_ISPRINT | mx_MIME_DISPLAY_DEL_CNTRL)))
						goto jleave;
					rv = savestrbuf(to.s, to.l);
					su_FREE(to.s);
				}
				goto jleave;
			default:
				/* Not our desired parameter, skip and continue */
				break;
			}
		}

jskip1st:
		if(*(p = a_mpm_skip(p)) == '\0')
			goto jleave;
	}

jleave:
	NYD_OU;
	return rv;
}

s8
mx_mime_param_create(boole clean_is_ascii, struct str *result, char const *name, char const *value,
		struct mx_mime_probe_charset_ctx const *mpccp){
	/* TODO All this needs rework when we have (1) a real string and even more
	 * TODO (2) use objects instead of stupid string concat; it's temporary
	 * TODO I.e., this function should return a HeaderBodyParam */
	struct a_mpm_builder top;
	uz i;
	NYD_IN;

	STRUCT_ZERO(struct str, result);
	STRUCT_ZERO(struct a_mpm_builder, &top);
	top.mpb_result = result;

	if((i = su_cs_len(top.mpb_name = name)) >= U32_MAX)
		goto jleave;
	top.mpb_name_len = S(u32,i);

	if((i = su_cs_len(top.mpb_value = value)) >= U32_MAX)
		goto jleave;
	top.mpb_value_len = S(u32,i);

	/* Strictly speaking .., but extending *ttycharset-detect* logic also to MIME parameters seems logical.
	 * Shamelessly reuse name */
	mx_mime_probe_head_cp(&name, value, mpccp);
	if((i = su_cs_len(name)) >= U32_MAX)
		goto jleave;
	top.mpb_csx_len = S(u32,i);
	top.mpb_cs8 = name;
#if 0 /* TODO */
	top.mpb_cs7 = mpccp->mpcc_cs_7bit;
	if((i = su_cs_len(top.mpb_cs7)) > top.mpb_csx_len)
		top.mpb_csx_len = S(u32,i);
#endif
	/* (charset result of iconv_norm_name()) */
	ASSERT(!su_cs_cmp(name, n_iconv_norm_name(name, TRU1)));
	top.mpb_is_utf8 = n_iconv_name_is_utf8(name);
	top.mpb_is_enc = !clean_is_ascii && !mpccp->mpcc_cs_7bit_is_ascii;
	/* C99 */{
		void *lofi_snap;

		lofi_snap = su_mem_bag_lofi_snap_create(su_MEM_BAG_SELF);
		a_mpm_create(&top);
		su_mem_bag_lofi_snap_gut(su_MEM_BAG_SELF, lofi_snap);
	}

jleave:
	NYD_OU;
	return top.mpb_rv;
}

char *
mx_mime_param_boundary_get(char const *headerbody, uz *len){
	char *q, *p;
	NYD_IN;

	q = NIL;

	if((p = mx_mime_param_get("boundary", headerbody)) != NIL){
		uz i;

		i = su_cs_len(p);
		if(len != NIL)
			*len = i + 2;

		q = su_AUTO_ALLOC(i + 2 +1);
		q[0] = q[1] = '-';
		su_mem_copy(&q[2], p, i);
		q[i + 2] = '\0';
	}

	NYD_OU;
	return q;
}

char *
mx_mime_param_boundary_create(void){
	/* TODO when header fun docu todo is addressed, RFC 2045 says
	 * TODO (A good strategy is to choose a boundary that includes a character sequence such as "=_" which can
	 * TODO  never  appear in a quoted-printable body.  See the definition of multipart messages in RFC 2046.) */
	static u32 reprocnt;
	char *bp;
	NYD_IN;

	bp = su_AUTO_ALLOC(36 + 6 +1);
	bp[0] = bp[2] = bp[39] = bp[41] = '=';
	bp[1] = bp[40] = '-';
	su_mem_copy(bp + 3, mx_random_create_cp(36, &reprocnt), 36);
	bp[42] = '\0';

	NYD_OU;
	return bp;
}

#include "su/code-ou.h"
#undef su_FILE
#undef mx_SOURCE
#undef mx_SOURCE_MIME_PARAM
/* s-itt-mode */
