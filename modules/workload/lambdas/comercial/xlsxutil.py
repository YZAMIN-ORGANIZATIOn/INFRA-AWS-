"""Le planilha xlsx simples (inlineStr ou sharedStrings). Stdlib only."""
from io import BytesIO
import zipfile
import xml.etree.ElementTree as ET

NS = {"m": "http://schemas.openxmlformats.org/spreadsheetml/2006/main"}


def _cell_text(cell, strings):
    t = cell.attrib.get("t")
    if t == "inlineStr":
        node = cell.find("m:is/m:t", NS)
        return node.text if node is not None and node.text else ""
    v = cell.find("m:v", NS)
    if v is None or v.text is None:
        return ""
    if t == "s":
        return strings[int(v.text)]
    return v.text


def read_xlsx_rows(path_or_bytes):
    if isinstance(path_or_bytes, (bytes, bytearray)):
        src = BytesIO(path_or_bytes)
    else:
        src = path_or_bytes
    zf = zipfile.ZipFile(src)
    strings = []
    if "xl/sharedStrings.xml" in zf.namelist():
        root = ET.fromstring(zf.read("xl/sharedStrings.xml"))
        for si in root.findall("m:si", NS):
            texts = [t.text or "" for t in si.findall(".//m:t", NS)]
            strings.append("".join(texts))
    sheet = ET.fromstring(zf.read("xl/worksheets/sheet1.xml"))
    rows = []
    for row in sheet.findall("m:sheetData/m:row", NS):
        rows.append([_cell_text(c, strings) for c in row.findall("m:c", NS)])
    zf.close()
    if not rows:
        return []
    headers = [h.strip() for h in rows[0]]
    out = []
    for raw in rows[1:]:
        if not any(raw):
            continue
        item = {headers[i]: (raw[i] if i < len(raw) else "") for i in range(len(headers))}
        out.append(item)
    return out
