import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Writes a minimal but valid PowerPoint file (16:9). Each slide is one
/// full-slide picture (the slide as drawn in the app, charts included) and
/// carries the presenter's narration as speaker notes. No external packages
/// beyond `archive` (zip), so it works on Android, iOS, desktop and web.
class PptxExport {
  PptxExport._();

  static const _cx = 12192000; // 13.333 in
  static const _cy = 6858000; // 7.5 in

  static Uint8List build({
    required String title,
    required List<Uint8List> slidePngs,
    required List<String> notes,
  }) {
    assert(slidePngs.length == notes.length);
    final n = slidePngs.length;
    final a = Archive();
    void add(String path, String xml) {
      final bytes = utf8.encode(xml);
      a.addFile(ArchiveFile(path, bytes.length, bytes));
    }

    add('[Content_Types].xml', _contentTypes(n));
    add('_rels/.rels', _rootRels);
    add('docProps/core.xml', _core(title));
    add('docProps/app.xml', _app(n));
    add('ppt/presentation.xml', _presentation(n));
    add('ppt/_rels/presentation.xml.rels', _presentationRels(n));
    add('ppt/theme/theme1.xml', _theme('PMA'));
    add('ppt/theme/theme2.xml', _theme('PMA Notes'));
    add('ppt/slideMasters/slideMaster1.xml', _slideMaster);
    add('ppt/slideMasters/_rels/slideMaster1.xml.rels', _slideMasterRels);
    add('ppt/slideLayouts/slideLayout1.xml', _slideLayout);
    add('ppt/slideLayouts/_rels/slideLayout1.xml.rels', _slideLayoutRels);
    add('ppt/notesMasters/notesMaster1.xml', _notesMaster);
    add('ppt/notesMasters/_rels/notesMaster1.xml.rels', _notesMasterRels);
    for (var i = 1; i <= n; i++) {
      final png = slidePngs[i - 1];
      a.addFile(ArchiveFile('ppt/media/image$i.png', png.length, png));
      add('ppt/slides/slide$i.xml', _slide(i));
      add('ppt/slides/_rels/slide$i.xml.rels', _slideRels(i));
      add('ppt/notesSlides/notesSlide$i.xml', _notesSlide(notes[i - 1]));
      add('ppt/notesSlides/_rels/notesSlide$i.xml.rels', _notesSlideRels(i));
    }
    return Uint8List.fromList(ZipEncoder().encode(a)!);
  }

  static String _esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  static const _hdr = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
  static const _nsA =
      'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"';
  static const _nsR =
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"';
  static const _nsP =
      'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"';
  static const _rel =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

  static String _contentTypes(int n) =>
      '$_hdr'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Default Extension="png" ContentType="image/png"/>'
      '<Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/>'
      '<Override PartName="/ppt/slideMasters/slideMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml"/>'
      '<Override PartName="/ppt/slideLayouts/slideLayout1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml"/>'
      '<Override PartName="/ppt/notesMasters/notesMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.notesMaster+xml"/>'
      '<Override PartName="/ppt/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>'
      '<Override PartName="/ppt/theme/theme2.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>'
      '<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>'
      '<Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>'
      '${[for (var i = 1; i <= n; i++) '<Override PartName="/ppt/slides/slide$i.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/><Override PartName="/ppt/notesSlides/notesSlide$i.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.notesSlide+xml"/>'].join()}'
      '</Types>';

  static const _rootRels =
      '$_hdr'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$_rel/officeDocument" Target="ppt/presentation.xml"/>'
      '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>'
      '<Relationship Id="rId3" Type="$_rel/extended-properties" Target="docProps/app.xml"/>'
      '</Relationships>';

  static String _core(String title) =>
      '$_hdr'
      '<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" '
      'xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" '
      'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">'
      '<dc:title>${_esc(title)}</dc:title><dc:creator>PMA</dc:creator>'
      '<dcterms:created xsi:type="dcterms:W3CDTF">${DateTime.now().toUtc().toIso8601String().split('.').first}Z</dcterms:created>'
      '</cp:coreProperties>';

  static String _app(int n) =>
      '$_hdr'
      '<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties">'
      '<Application>PMA</Application><Slides>$n</Slides><Notes>$n</Notes></Properties>';

  static String _presentation(int n) =>
      '$_hdr<p:presentation $_nsA $_nsR $_nsP saveSubsetFonts="1">'
      '<p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst>'
      '<p:notesMasterIdLst><p:notesMasterId r:id="rId2"/></p:notesMasterIdLst>'
      '<p:sldIdLst>${[for (var i = 1; i <= n; i++) '<p:sldId id="${255 + i}" r:id="rId${i + 10}"/>'].join()}</p:sldIdLst>'
      '<p:sldSz cx="$_cx" cy="$_cy"/><p:notesSz cx="6858000" cy="9144000"/>'
      '</p:presentation>';

  static String _presentationRels(int n) =>
      '$_hdr'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$_rel/slideMaster" Target="slideMasters/slideMaster1.xml"/>'
      '<Relationship Id="rId2" Type="$_rel/notesMaster" Target="notesMasters/notesMaster1.xml"/>'
      '<Relationship Id="rId3" Type="$_rel/theme" Target="theme/theme1.xml"/>'
      '${[for (var i = 1; i <= n; i++) '<Relationship Id="rId${i + 10}" Type="$_rel/slide" Target="slides/slide$i.xml"/>'].join()}'
      '</Relationships>';

  static String _theme(String name) =>
      '$_hdr<a:theme $_nsA name="$name"><a:themeElements>'
      '<a:clrScheme name="PMA">'
      '<a:dk1><a:srgbClr val="1C1A1F"/></a:dk1><a:lt1><a:srgbClr val="FFFFFF"/></a:lt1>'
      '<a:dk2><a:srgbClr val="2B2A30"/></a:dk2><a:lt2><a:srgbClr val="F6F3F1"/></a:lt2>'
      '<a:accent1><a:srgbClr val="FF6A3D"/></a:accent1><a:accent2><a:srgbClr val="E8431F"/></a:accent2>'
      '<a:accent3><a:srgbClr val="FFA24C"/></a:accent3><a:accent4><a:srgbClr val="2FA866"/></a:accent4>'
      '<a:accent5><a:srgbClr val="F0A202"/></a:accent5><a:accent6><a:srgbClr val="E5383B"/></a:accent6>'
      '<a:hlink><a:srgbClr val="E8431F"/></a:hlink><a:folHlink><a:srgbClr val="6E6872"/></a:folHlink>'
      '</a:clrScheme>'
      '<a:fontScheme name="PMA"><a:majorFont><a:latin typeface="Calibri"/><a:ea typeface=""/><a:cs typeface=""/></a:majorFont>'
      '<a:minorFont><a:latin typeface="Calibri"/><a:ea typeface=""/><a:cs typeface=""/></a:minorFont></a:fontScheme>'
      '<a:fmtScheme name="PMA"><a:fillStyleLst>'
      '<a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill>'
      '</a:fillStyleLst><a:lnStyleLst>'
      '<a:ln w="9525"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln><a:ln w="25400"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln><a:ln w="38100"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln>'
      '</a:lnStyleLst><a:effectStyleLst><a:effectStyle><a:effectLst/></a:effectStyle><a:effectStyle><a:effectLst/></a:effectStyle><a:effectStyle><a:effectLst/></a:effectStyle></a:effectStyleLst>'
      '<a:bgFillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:bgFillStyleLst>'
      '</a:fmtScheme></a:themeElements></a:theme>';

  static const _emptyTree =
      '<p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
      '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr></p:spTree>';

  static const _clrMap =
      '<p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" '
      'accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>';

  static const _slideMaster =
      '$_hdr<p:sldMaster $_nsA $_nsR $_nsP><p:cSld>'
      '<p:bg><p:bgPr><a:solidFill><a:srgbClr val="F6F3F1"/></a:solidFill><a:effectLst/></p:bgPr></p:bg>'
      '$_emptyTree</p:cSld>$_clrMap'
      '<p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/></p:sldLayoutIdLst>'
      '<p:txStyles><p:titleStyle/><p:bodyStyle/><p:otherStyle/></p:txStyles></p:sldMaster>';

  static const _slideMasterRels =
      '$_hdr'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$_rel/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>'
      '<Relationship Id="rId2" Type="$_rel/theme" Target="../theme/theme1.xml"/>'
      '</Relationships>';

  static const _slideLayout =
      '$_hdr<p:sldLayout $_nsA $_nsR $_nsP type="blank" preserve="1">'
      '<p:cSld name="Blank">$_emptyTree</p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sldLayout>';

  static const _slideLayoutRels =
      '$_hdr'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$_rel/slideMaster" Target="../slideMasters/slideMaster1.xml"/>'
      '</Relationships>';

  static const _notesMaster =
      '$_hdr<p:notesMaster $_nsA $_nsR $_nsP><p:cSld>'
      '<p:bg><p:bgRef idx="1001"><a:schemeClr val="bg1"/></p:bgRef></p:bg>'
      '<p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
      '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>'
      '<p:sp><p:nvSpPr><p:cNvPr id="2" name="Notes Placeholder"/><p:cNvSpPr><a:spLocks noGrp="1"/></p:cNvSpPr><p:nvPr><p:ph type="body" idx="1"/></p:nvPr></p:nvSpPr>'
      '<p:spPr><a:xfrm><a:off x="685800" y="4343400"/><a:ext cx="5486400" cy="4114800"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr>'
      '<p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:endParaRPr lang="en-US"/></a:p></p:txBody></p:sp>'
      '</p:spTree></p:cSld>$_clrMap<p:notesStyle/></p:notesMaster>';

  static const _notesMasterRels =
      '$_hdr'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$_rel/theme" Target="../theme/theme2.xml"/>'
      '</Relationships>';

  static String _slide(int i) =>
      '$_hdr<p:sld $_nsA $_nsR $_nsP><p:cSld><p:spTree>'
      '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
      '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>'
      '<p:pic><p:nvPicPr><p:cNvPr id="2" name="Slide $i" descr="PMA weekly review, slide $i"/><p:cNvPicPr><a:picLocks noChangeAspect="1"/></p:cNvPicPr><p:nvPr/></p:nvPicPr>'
      '<p:blipFill><a:blip r:embed="rId2"/><a:stretch><a:fillRect/></a:stretch></p:blipFill>'
      '<p:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$_cx" cy="$_cy"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr></p:pic>'
      '</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sld>';

  static String _slideRels(int i) =>
      '$_hdr'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$_rel/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>'
      '<Relationship Id="rId2" Type="$_rel/image" Target="../media/image$i.png"/>'
      '<Relationship Id="rId3" Type="$_rel/notesSlide" Target="../notesSlides/notesSlide$i.xml"/>'
      '</Relationships>';

  static String _notesSlide(String text) =>
      '$_hdr<p:notes $_nsA $_nsR $_nsP><p:cSld><p:spTree>'
      '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
      '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>'
      '<p:sp><p:nvSpPr><p:cNvPr id="2" name="Notes"/><p:cNvSpPr><a:spLocks noGrp="1"/></p:cNvSpPr><p:nvPr><p:ph type="body" idx="1"/></p:nvPr></p:nvSpPr>'
      '<p:spPr/><p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:r><a:rPr lang="en-US" dirty="0"/><a:t>${_esc(text)}</a:t></a:r></a:p></p:txBody></p:sp>'
      '</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:notes>';

  static String _notesSlideRels(int i) =>
      '$_hdr'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$_rel/notesMaster" Target="../notesMasters/notesMaster1.xml"/>'
      '<Relationship Id="rId2" Type="$_rel/slide" Target="../slides/slide$i.xml"/>'
      '</Relationships>';
}
