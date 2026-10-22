#!/usr/bin/env python3
"""Post-pass for the merged CloudLocker report.

The Word COM merge (merge.ps1) inserts contents + section breaks, and Word
imports each source's header/footer parts, but the section properties
(page size, margins, columns, page numbering restart, titlePg) of the
inserted sections remain copies of the FIRST document. This script rebuilds
every <w:sectPr> from its true source template and adds empty header/footer
references where a section would otherwise inherit the previous section's
header/footer (OOXML: no reference == inherit from previous).

Usage: python post_pass.py <merged.docx> <filled-src-dir> [--in-place]
"""
import os
import re
import shutil
import sys
import zipfile
import xml.etree.ElementTree as ET

W_NS = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
R_NS = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships'
CT_HEADER = 'application/vnd.openxmlformats-officedocument.wordprocessingml.header+xml'
CT_FOOTER = 'application/vnd.openxmlformats-officedocument.wordprocessingml.footer+xml'
REL_HEADER = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships/header'
REL_FOOTER = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships/footer'

SECTPR_RE = re.compile(r'<w:sectPr\b.*?</w:sectPr>', re.S)
REF_RE = re.compile(r'<w:(header|footer)Reference\b([^>]*)/>')
CHILD_RE = re.compile(r'<w:(?:header|footer)Reference\b[^>]*/>|<w:\w+(?:\s[^>]*?)?/>|<w:\w+(?:\s[^>]*?)?>.*?</w:\w+>', re.S)


def parse_ref(elem_text):
    kind = re.match(r'<w:(header|footer)Reference', elem_text).group(1)
    t = re.search(r'w:type="([^"]+)"', elem_text)
    rid = re.search(r'r:id="([^"]+)"', elem_text)
    return kind, (t.group(1) if t else 'default'), rid.group(1)


def sectpr_children(inner):
    """Split sectPr inner XML into (refs, others), preserving order.
    Whitespace between elements is dropped (insignificant in XML)."""
    refs, others = [], []
    pos = 0
    for m in CHILD_RE.finditer(inner):
        if inner[pos:m.start()].strip():
            raise ValueError('unparsed gap in sectPr: %r' % inner[pos:m.start()])
        pos = m.end()
        txt = m.group(0)
        if txt.startswith('<w:headerReference') or txt.startswith('<w:footerReference'):
            refs.append(parse_ref(txt))
        else:
            others.append(txt)
    if inner[pos:].strip():
        raise ValueError('trailing junk in sectPr: %r' % inner[pos:])
    return refs, others


def get_source(fp):
    z = zipfile.ZipFile(fp)
    doc = z.read('word/document.xml').decode('utf-8')
    m = SECTPR_RE.search(doc)
    if not m:
        raise ValueError('no sectPr in ' + fp)
    if len(SECTPR_RE.findall(doc)) != 1:
        raise ValueError('expected 1 sectPr in ' + fp)
    open_tag = re.match(r'<w:sectPr[^>]*>', m.group(0)).group(0)
    inner = m.group(0)[len(open_tag):-len('</w:sectPr>')]
    refs, others = sectpr_children(inner)
    rels = z.read('word/_rels/document.xml.rels').decode('utf-8')
    rmap = {}
    for rel in re.findall(r'<Relationship\b[^>]*/>', rels):
        rid = re.search(r'Id="([^"]+)"', rel).group(1)
        tgt = re.search(r'Target="([^"]+)"', rel).group(1)
        rmap[rid] = tgt
    parts = {}
    for kind, t, rid in refs:
        tgt = rmap[rid]
        part = tgt.lstrip('/') if tgt.startswith('/') else 'word/' + tgt
        parts[(kind, t)] = part
    title_pg = '<w:titlePg' in inner
    settings = z.read('word/settings.xml').decode('utf-8')
    even_odd = 'evenAndOddHeaders' in settings
    z.close()
    return dict(open_tag=open_tag, refs=refs, others=others, parts=parts,
                title_pg=title_pg, even_odd=even_odd)


def main():
    merged = sys.argv[1]
    src_dir = sys.argv[2]
    in_place = '--in-place' in sys.argv

    sources = sorted(f for f in os.listdir(src_dir) if f.endswith('.docx'))
    srcs = [get_source(os.path.join(src_dir, f)) for f in sources]
    print('sources:', len(srcs))

    z = zipfile.ZipFile(merged)
    entries = {n: z.read(n) for n in z.namelist()}
    infos = {n: z.getinfo(n) for n in z.namelist()}
    z.close()

    doc = entries['word/document.xml'].decode('utf-8')
    rels = entries['word/_rels/document.xml.rels'].decode('utf-8')
    ct = entries['[Content_Types].xml'].decode('utf-8')
    settings = entries['word/settings.xml'].decode('utf-8')
    even_odd = 'evenAndOddHeaders' in settings
    print('merged evenAndOddHeaders:', even_odd)

    sectprs = list(SECTPR_RE.finditer(doc))
    if len(sectprs) != len(srcs):
        raise SystemExit('sectPr count %d != sources %d' % (len(sectprs), len(srcs)))

    # existing relationship ids / part names
    used_ids = set(re.findall(r'Id="([^"]+)"', rels))

    new_rels = []
    new_ct = []
    new_parts = {}
    empty_n = 0
    report = []

    def unique_id(base):
        i = 0
        while '%s%d' % (base, i) in used_ids:
            i += 1
        uid = '%s%d' % (base, i)
        used_ids.add(uid)
        return uid

    # replace from last to first so earlier match positions stay valid
    for idx in range(len(srcs) - 1, -1, -1):
        k = idx + 1
        src = srcs[idx]
        sectprs_now = list(SECTPR_RE.finditer(doc))
        if len(sectprs_now) != len(srcs):
            raise SystemExit('sectPr count changed after rewrite')
        m = sectprs_now[idx]
        cur_open = re.match(r'<w:sectPr[^>]*>', m.group(0)).group(0)
        cur_inner = m.group(0)[len(cur_open):-len('</w:sectPr>')]
        cur_refs, _ = sectpr_children(cur_inner)
        cur_by_type = {(kind, t): rid for kind, t, rid in cur_refs}

        # sanity: the types imported by Word must equal the types the source defines
        src_types = set(src['parts'].keys())
        cur_types = set(cur_by_type.keys())
        if src_types != cur_types:
            raise SystemExit('section %d: imported ref types %r != source types %r'
                             % (k, sorted(cur_types), sorted(src_types)))

        ref_elems = []
        empties = []
        for kind, t, rid in cur_refs:  # keep Word-imported refs as-is
            ref_elems.append('<w:%sReference w:type="%s" r:id="%s"/>' % (kind, t, rid))

        # empty refs where the section would otherwise inherit:
        #   - default header/footer are always rendered -> must exist
        #   - first page header/footer rendered only when titlePg is on
        #   - even header/footer rendered only when evenAndOddHeaders is on
        for kind in ('header', 'footer'):
            needed = [('default', True)]
            if src['title_pg']:
                needed.append(('first', True))
            if even_odd:
                needed.append(('even', True))
            for t, _ in needed:
                if (kind, t) in src['parts']:
                    continue
                empty_n += 1
                part_name = 'word/empty%s%d_%s.xml' % (kind[0], k, t)
                if kind == 'header':
                    body = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\r\n'
                            '<w:hdr xmlns:w="%s"><w:p/></w:hdr>' % W_NS)
                    ctype, relt = CT_HEADER, REL_HEADER
                else:
                    body = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\r\n'
                            '<w:ftr xmlns:w="%s"><w:p/></w:ftr>' % W_NS)
                    ctype, relt = CT_FOOTER, REL_FOOTER
                new_parts[part_name] = body.encode('utf-8')
                rid2 = unique_id('rIdEmptyHF%d%s%s' % (k, kind[0], t))
                new_rels.append('<Relationship Id="%s" Type="%s" Target="%s"/>'
                                % (rid2, relt, part_name.split('word/', 1)[1]))
                new_ct.append('<Override PartName="/%s" ContentType="%s"/>' % (part_name, ctype))
                ref_elems.append('<w:%sReference w:type="%s" r:id="%s"/>' % (kind, t, rid2))
                empties.append((kind, t))
            # note: if source defines the type, its (imported) ref is already above

        new_inner = ''.join(ref_elems) + ''.join(src['others'])
        new_sectpr = src['open_tag'] + new_inner + '</w:sectPr>'
        # verify it parses
        ET.fromstring(new_sectpr.replace('<w:sectPr', '<w:sectPr xmlns:w="%s" xmlns:r="%s"'
                                         % (W_NS, R_NS), 1))
        report.append((k, sources[idx], len(ref_elems), empties,
                       'titlePg' if src['title_pg'] else '-'))
        doc = doc[:m.start()] + new_sectpr + doc[m.end():]

    # rebuild rels: drop nothing (Word-imported hf rels are all still referenced),
    # append empty-part relationships
    if new_rels:
        rels = rels.replace('</Relationships>', ''.join(new_rels) + '</Relationships>')
    if new_ct:
        ct = ct.replace('</Types>', ''.join(new_ct) + '</Types>')

    entries['word/document.xml'] = doc.encode('utf-8')
    entries['word/_rels/document.xml.rels'] = rels.encode('utf-8')
    entries['[Content_Types].xml'] = ct.encode('utf-8')
    entries.update(new_parts)

    # ---- validation ----
    ET.fromstring(entries['word/document.xml'])
    ET.fromstring(entries['word/_rels/document.xml.rels'])
    ET.fromstring(entries['[Content_Types].xml'])

    rel_ids = set(re.findall(r'Id="([^"]+)"', rels))
    for rid in set(re.findall(r'r:id="([^"]+)"', doc)):
        if rid not in rel_ids:
            raise SystemExit('dangling r:id: ' + rid)
    part_names = set(entries.keys())
    for rel in re.findall(r'<Relationship\b[^>]*/>', rels):
        tgt = re.search(r'Target="([^"]+)"', rel).group(1)
        if tgt.startswith('http'):
            continue
        tpart = tgt.lstrip('/') if tgt.startswith('/') else 'word/' + tgt
        if tpart not in part_names:
            raise SystemExit('missing rel target: ' + tpart)
    for name in re.findall(r'PartName="([^"]+)"', ct):
        if not name.startswith('/'):
            raise SystemExit('PartName without leading slash: ' + name)
        if name.lstrip('/') not in part_names:
            raise SystemExit('missing content-type part: ' + name)
    # every part must be covered by a content type
    covered = set(n for n in re.findall(r'PartName="([^"]+)"', ct))
    defaults = re.findall(r'<Default Extension="([^"]+)"', ct)
    for n in entries:
        if n == '[Content_Types].xml':
            continue
        if '/' not in n:
            continue
        ext = n.rsplit('.', 1)[-1]
        if ('/' + n) not in covered and ext not in defaults:
            raise SystemExit('part without content type: ' + n)

    out = merged if in_place else merged.replace('.docx', '_wired.docx')
    with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as zo:
        for n, data in entries.items():
            if n in infos and n not in new_parts:
                zi = zipfile.ZipInfo(n, date_time=infos[n].date_time)
                zi.compress_type = zipfile.ZIP_DEFLATED
                zo.writestr(zi, data)
            else:
                zo.writestr(n, data)

    print('wrote:', out)
    print('empty header/footer parts created:', empty_n)
    print('section summary (k, source, refs, empties, titlePg):')
    for row in sorted(report):
        print('  ', row)


if __name__ == '__main__':
    main()
