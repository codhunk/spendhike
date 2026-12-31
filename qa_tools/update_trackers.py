"""Patch QA tracker copies using only Python's standard OOXML/ZIP support.

The prescribed spreadsheet runtime crashes while importing these templates.
This script changes cell contents in copied files and retains untouched ZIP parts.
"""
from collections import Counter
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
import json
import re
import xml.etree.ElementTree as ET

BASE = Path('spendhike_backend/src/docs/qa')
OUT = Path('outputs/spendhike-qa-20261231')
OUT.mkdir(parents=True, exist_ok=True)
RUN = json.loads(Path('qa_evidence/RUN-20261231-01-api-results.json').read_text())
RETEST = json.loads(Path('qa_evidence/RUN-20261231-03-api-results.json').read_text())
AUTHZ = json.loads(Path('qa_evidence/RUN-20261231-04-api-results.json').read_text())
BROWSER_RESULT_FILE = Path('qa_evidence/RUN-20261231-05-playwright-results.json')
BROWSER = json.loads(BROWSER_RESULT_FILE.read_text()) if BROWSER_RESULT_FILE.exists() else None
PW_AUTHZ = json.loads(Path('qa_evidence/RUN-20261231-06-playwright-results.json').read_text())
LOAD = json.loads(Path('qa_evidence/RUN-20261231-07-load-results.json').read_text())
REPORT_DATA = json.loads(Path('qa_evidence/RUN-20261231-08-api-results.json').read_text())
COMMIT = Path('qa_evidence/commit.txt').read_text().strip()
EVIDENCE = 'qa_evidence/RUN-20261231-01-api-results.json'
RETEST_EVIDENCE = 'qa_evidence/RUN-20261231-03-api-results.json'
AUTHZ_EVIDENCE = 'qa_evidence/RUN-20261231-04-api-results.json'
PW_AUTHZ_EVIDENCE = 'qa_evidence/RUN-20261231-06-playwright-results.json'
LOAD_EVIDENCE = 'qa_evidence/RUN-20261231-07-load-results.json'
REPORT_DATA_EVIDENCE = 'qa_evidence/RUN-20261231-08-api-results.json'
FLUTTER_REPORT_EVIDENCE = 'qa_evidence/flutter-report-retest.log'
BROWSER_EVIDENCE = str(BROWSER_RESULT_FILE).replace('\\','/')
REPORT = 'qa_evidence/QA_REPORT.md'
DATE = '2026-12-31'
M = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main'
R = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships'
ET.register_namespace('', M)
ET.register_namespace('r', R)

def q(name): return '{' + M + '}' + name
def colnum(ref):
    n = 0
    for c in re.match(r'[A-Z]+', ref)[0]: n = n * 26 + ord(c) - 64
    return n

class Book:
    def __init__(self, filename):
        self.filename = filename
        self.source = BASE / filename
        with ZipFile(self.source) as z:
            self.parts = {n: z.read(n) for n in z.namelist()}
        wb = ET.fromstring(self.parts['xl/workbook.xml'])
        rels = ET.fromstring(self.parts['xl/_rels/workbook.xml.rels'])
        byid = {x.attrib['Id']: x.attrib['Target'] for x in rels}
        self.paths = {}
        for sh in wb.find(q('sheets')):
            target = byid[sh.attrib['{' + R + '}id']].lstrip('/')
            self.paths[sh.attrib['name']] = target if target.startswith('xl/') else 'xl/' + target
        self.sheets = {name: ET.fromstring(self.parts[p]) for name,p in self.paths.items()}
        self.shared = []
        if 'xl/sharedStrings.xml' in self.parts:
            sr = ET.fromstring(self.parts['xl/sharedStrings.xml'])
            self.shared = [''.join(t.text or '' for t in si.iter(q('t'))) for si in sr.findall(q('si'))]

    def cell(self, sheet, ref, value=None, write=False):
        root = self.sheets[sheet]
        sd = root.find(q('sheetData'))
        rownum = int(re.search(r'\d+', ref)[0])
        row = next((x for x in sd.findall(q('row')) if int(x.attrib['r']) == rownum), None)
        if row is None and write:
            row = ET.Element(q('row'), {'r':str(rownum)})
            at = next((i for i,x in enumerate(sd) if x.tag == q('row') and int(x.attrib['r']) > rownum), len(sd))
            sd.insert(at,row)
        if row is None: return None
        c = next((x for x in row.findall(q('c')) if x.attrib.get('r') == ref), None)
        if c is None and write:
            c = ET.Element(q('c'), {'r':ref})
            at = next((i for i,x in enumerate(row) if x.tag == q('c') and colnum(x.attrib['r']) > colnum(ref)),len(row))
            row.insert(at,c)
        if c is None: return None
        if not write:
            v = c.find(q('v'))
            if c.attrib.get('t') == 's' and v is not None: return self.shared[int(v.text)]
            if c.attrib.get('t') == 'inlineStr': return ''.join(t.text or '' for t in c.iter(q('t')))
            return v.text if v is not None else None
        for child in list(c):
            if child.tag in (q('v'),q('is'),q('f')): c.remove(child)
        if isinstance(value,(int,float)):
            c.attrib['t'] = 'n'
            ET.SubElement(c,q('v')).text = str(value)
        else:
            c.attrib['t'] = 'inlineStr'
            inline = ET.SubElement(c,q('is'))
            t = ET.SubElement(inline,q('t'))
            t.text = str(value)
            if str(value).startswith(' ') or str(value).endswith(' '): t.set('{http://www.w3.org/XML/1998/namespace}space','preserve')

    def set(self, sheet, ref, value): self.cell(sheet, ref, value, True)
    def save(self):
        for name,p in self.paths.items(): self.parts[p] = ET.tostring(self.sheets[name],encoding='utf-8',xml_declaration=True)
        wb = ET.fromstring(self.parts['xl/workbook.xml'])
        calc = wb.find(q('calcPr'))
        if calc is None: calc = ET.SubElement(wb,q('calcPr'))
        calc.set('fullCalcOnLoad','1')
        self.parts['xl/workbook.xml'] = ET.tostring(wb,encoding='utf-8',xml_declaration=True)
        dest = OUT / self.filename
        with ZipFile(dest,'w',ZIP_DEFLATED) as z:
            for n,data in self.parts.items(): z.writestr(n,data)
        with ZipFile(dest) as z:
            assert z.testzip() is None
        return dest

def make_blocked():
    b={}
    def add(ids, reason, key='BLK-SCOPE'):
        for x in ids: b[x]=(key,reason)
    add([f'CAT-{i:02}' for i in range(1,7)],'Category management and budgets absent; product scope decision required.')
    add([f'IMP-{i:02}' for i in (1,2,3,4,5,7)],'SMS import, location ingestion and webhook features absent; product scope decision required.')
    add(['MOB-05'],'Offline write queue absent; product scope decision required.')
    add(['MOB-02','MOB-06','MOB-07','MOB-08','MOB-09','PERF-05'],'Approved device/OS matrix and devices unavailable.','BLK-DEVICE')
    add(['API-06'],'List API has a limit parameter but no page/cursor contract; product scope decision required.')
    add([f'DB-{i:02}' for i in (7,8,9,10)]+[f'OPS-{i:02}' for i in range(1,7)],'Approved staging, representative dataset or operations evidence unavailable.','BLK-ENV')
    add([f'PERF-{i:02}' for i in (1,2,3,4,6)],'Workload targets, SLOs and stop ceilings are blank in the performance plan.','BLK-PERF')
    add(['SEC-07'],'Approved staging TLS endpoint and device certificate test environment unavailable.','BLK-ENV')
    add(['SEC-09'],'Client source secret finding recorded as DEF-006; complete dependency and deployment scan pending.','BLK-SCAN')
    return b

blocked=make_blocked()
partial={'AUTH-04','TXN-05','DB-03','API-05','SEC-01','SEC-08'}
defects={'SEC-01':'DEF-001','DB-02':'DEF-002','SEC-08':'DEF-003','AUTH-02':'DEF-004','API-05':'DEF-005'}
results={x['id']:x for x in RUN['results']}
retest_results={x['id']:x for x in RETEST['results']}
cases=Book('05_Test_Cases_and_Traceability.xlsx')
snapshot=[]
for row in range(6,95):
    id=cases.cell('Test Cases',f'B{row}')
    result=retest_results.get(id,results.get(id))
    evidence=(RETEST_EVIDENCE if id=='AUTH-02' else AUTHZ_EVIDENCE) if id in retest_results else EVIDENCE
    if id in ('SEC-01','DB-02','SEC-08'): evidence += '; '+PW_AUTHZ_EVIDENCE
    b=blocked.get(id)
    status=(result['status'] if result and id not in partial else ('Blocked' if b or id=='SEC-08' else 'Not Run'))
    if result:
        for col,value in {'K':result['detail'],'L':status,'N':evidence,'O':'QA automation','P':DATE,
                          'Q':('Partial check only; remaining documented steps unexecuted. ' if id in partial else '')+'Loopback API and disposable local MongoDB; commit '+COMMIT[:12]}.items():
            cases.set('Test Cases',f'{col}{row}',value)
        if id=='SEC-08': cases.set('Test Cases',f'Q{row}',
            'Report endpoint scoping passed local retest. Documented expired-link variant has no approved implementation or test target; Blocked.')
        if id=='SEC-01': cases.set('Test Cases',f'Q{row}',
            'Group read and related member routes passed local retest. Documented group update/delete routes are absent; full case Not Run.')
        if id in defects: cases.set('Test Cases',f'M{row}',defects[id])
    elif b:
        cases.set('Test Cases',f'L{row}','Blocked')
        cases.set('Test Cases',f'Q{row}',f'{b[0]}: {b[1]} N/A requires product approval.')
    if id in ('PERF-01','PERF-06'):
        cases.set('Test Cases',f'N{row}',LOAD_EVIDENCE)
        cases.set('Test Cases',f'K{row}',
            'Exploratory loopback run: 80 requests at 4 RPS, zero API errors; 20 writes reconciled. Approved workload/SLO or staging write-heavy conditions absent.')
        cases.set('Test Cases',f'Q{row}',
            'Supplemental local load evidence only; documented case remains Blocked pending approved targets and representative staging.')
    if BROWSER and id in ('MOB-01','MOB-02'):
        cases.set('Test Cases',f'N{row}',BROWSER_EVIDENCE)
        cases.set('Test Cases',f'K{row}',
                  'Playwright web login loaded at 390×844 and 1280×800; six supplemental browser checks passed. Native install/device matrix not exercised.')
        prior=cases.cell('Test Cases',f'Q{row}') or ''
        cases.set('Test Cases',f'Q{row}',prior+' Supplemental browser evidence only; full documented case remains '+status+'.')
    snapshot.append({'id':id,'priority':cases.cell('Test Cases',f'F{row}'),'status':status,
                     'evidence':evidence if result else (LOAD_EVIDENCE if id in ('PERF-01','PERF-06') else (BROWSER_EVIDENCE if BROWSER and id in ('MOB-01','MOB-02') else '')),
                     'defect':defects.get(id) or (b[0] if b else ''),
                     'actual':result['detail'] if result else (b[1] if b else ('Playwright web startup only; native install untested.' if BROWSER and id=='MOB-01' else ''))})
for row in range(6,17):
    cases.set('Traceability',f'J{row}','Implementation reviewed at '+COMMIT[:12]+'; proposed criteria need product approval. See '+REPORT)
cases.save()

register=Book('06_Bug_Defect_Register.xlsx')
findings=[
('DEF-001','SEC-01','Cross-account group read','Groups','S1 Critical','P0','GET B group as A returned 200','A must receive 403/404','200 with B group details','spendhike_backend/src/controllers/groupController.ts:71'),
('DEF-002','DB-02','Cross-account transaction write','Transactions','S1 Critical','P0','POST to B group using A token returned 201','A must receive 403/404 and no write','201; B group gained A transaction','spendhike_backend/src/controllers/transactionController.ts:24'),
('DEF-003','SEC-08','Profit/loss report leaks other accounts','Reports','S1 Critical','P0','GET profit-loss as A after B expense','A report must exclude B records','A expense total 911.5; own amount 125.5','spendhike_backend/src/controllers/reportController.ts:49'),
('DEF-004','AUTH-02','Login errors disclose account existence','Authentication','S3 Medium','P1','Compare wrong-password and unknown-email responses','Same generic failure','Distinct messages for existing and absent accounts','spendhike_backend/src/controllers/authController.ts:173'),
('DEF-005','API-05','Malformed group ID returns server error','Groups/API','S3 Medium','P1','GET /groups/not-an-object-id with valid token','Safe 4xx without internal error detail','HTTP 500 from ObjectId cast failure','spendhike_backend/src/controllers/groupController.ts:71'),
('DEF-006','SEC-09','Cloudinary secret embedded in Flutter source','Mobile/config','S2 High','P1','Inspect CloudinaryService constants locally','Secret must stay server-side','API secret literal exists in client source','lib/services/cloudinary_service.dart:12'),
]
for row,d in enumerate(findings,6):
    root_cause={
        'DEF-001':'getGroupById queries by ID only; no owner/member predicate after token authentication.',
        'DEF-002':'createTransaction checks only that projectId exists; it does not verify caller membership or write permission before insert/balance update.',
        'DEF-003':'getProfitAndLoss starts with an empty aggregate match and accepts any projectId without checking the caller’s allowed groups.',
    }.get(d[0],'Pending engineering analysis')
    fields={'B':d[0],'C':d[1],'D':d[2],'E':d[3],'F':COMMIT,'G':d[4],'H':d[5],
            'I':'Open','J':'QA automation','K':DATE,'L':d[6],'M':d[7],'N':d[8],
            'O':EVIDENCE if row<11 else d[9],'P':root_cause,
            'Q':'Restrict access and rotate exposed credential where applicable','R':'Unassigned','W':d[9]}
    if d[0] in ('DEF-001','DEF-002','DEF-003','DEF-005'):
        fields.update({'I':'Fixed - local retest passed','Q':'Shared group authorization filter applied to affected routes.',
                       'T':'Pass on exact reproduction; full documented case may remain partial',
                       'U':AUTHZ_EVIDENCE+('; '+PW_AUTHZ_EVIDENCE if d[0] in ('DEF-001','DEF-002','DEF-003') else ''),
                       'W':'Local fix retested; release gates remain open.'})
    for col,value in fields.items(): register.set('Defect Register',f'{col}{row}',value)
register.save()

summary=Book('07_Test_Execution_Summary.xlsx')
for row,s in enumerate(snapshot,6):
    for col,value in {'D':s['status'],'E':s['evidence'],'F':s['defect'],'H':s['actual']}.items():
        if value: summary.set('Case Snapshot',f'{col}{row}',value)
runlog={'B':RUN['runId'],'C':DATE,'D':COMMIT,'E':'Loopback API; disposable local MongoDB',
        'F':'API/auth/ownership/data integrity','G':'QA automation','H':10,'I':5,'J':5,'K':0,'L':0,'M':0,
        'N':EVIDENCE,'O':'10 checks; 3 passing checks cover only part of their documented cases. Snapshot: 2 Pass, 5 Fail.'}
for col,value in runlog.items(): summary.set('Run Log',f'{col}6',value)
if BROWSER:
    browserlog={'B':BROWSER['runId'],'C':DATE,'D':COMMIT,'E':'Loopback Flutter web build; installed Chrome',
                'F':'Playwright browser UI','G':'QA automation','H':6,'I':6,'J':0,'K':0,'L':0,'M':0,
                'N':BROWSER_EVIDENCE,'O':'Six supplemental WEB checks passed; MOB-01/02 full criteria remain unpassed.'}
    for col,value in browserlog.items(): summary.set('Run Log',f'{col}7',value)
retest_counts=Counter(x['status'] for x in RETEST['results'])
retestlog={'B':RETEST['runId'],'C':DATE,'D':COMMIT,'E':'Loopback API; disposable local MongoDB',
           'F':'Authorization fix and regression checks','G':'QA automation','H':len(RETEST['results']),
           'I':retest_counts['Pass'],'J':retest_counts['Fail'],'K':0,'L':0,'M':0,
           'N':RETEST_EVIDENCE,'O':'Critical reproductions and adjacent routes passed; AUTH-02 remains failing.'}
for col,value in retestlog.items(): summary.set('Run Log',f'{col}8',value)
authzlog={'B':AUTHZ['runId'],'C':DATE,'D':COMMIT,'E':'Loopback API; disposable local MongoDB',
          'F':'Focused authorization regression','G':'QA automation','H':len(AUTHZ['results']),
          'I':len(AUTHZ['results']),'J':0,'K':0,'L':0,'M':0,
          'N':AUTHZ_EVIDENCE,'O':'All focused checks passed; AUTH-02 is tracked in the full suite.'}
for col,value in authzlog.items(): summary.set('Run Log',f'{col}9',value)
pwlog={'B':PW_AUTHZ['runId'],'C':DATE,'D':COMMIT,'E':'Playwright APIRequestContext; loopback API; disposable MongoDB',
       'F':'Cross-account authorization','G':'QA automation','H':len(PW_AUTHZ['results']),
       'I':len(PW_AUTHZ['results']),'J':0,'K':0,'L':0,'M':0,
       'N':PW_AUTHZ_EVIDENCE,'O':'Three critical defect reproductions passed in Playwright.'}
for col,value in pwlog.items(): summary.set('Run Log',f'{col}10',value)
loadlog={'B':LOAD['runId'],'C':DATE,'D':COMMIT,'E':'Loopback API; disposable local MongoDB',
         'F':'Exploratory bounded load','G':'QA automation',
         'H':LOAD['phases']['baseline']['requests']+LOAD['phases']['load']['requests'],
         'I':LOAD['phases']['baseline']['requests']+LOAD['phases']['load']['requests']-LOAD['phases']['load']['errors']-LOAD['phases']['baseline']['errors'],
         'J':LOAD['phases']['baseline']['errors']+LOAD['phases']['load']['errors'],
         'K':0,'L':0,'M':0,'N':LOAD_EVIDENCE,
         'O':'8 baseline reads at 1 RPS; 80 mixed requests at 4 RPS; 20 writes reconciled. No approved SLO.'}
for col,value in loadlog.items(): summary.set('Run Log',f'{col}11',value)
report_counts=Counter(x['status'] for x in REPORT_DATA['results'])
reportlog={'B':REPORT_DATA['runId'],'C':DATE,'D':COMMIT,'E':'Loopback API; disposable local MongoDB',
           'F':'Dynamic report data and authorization regression','G':'QA automation',
           'H':len(REPORT_DATA['results']),'I':report_counts['Pass'],'J':report_counts['Fail'],
           'K':0,'L':0,'M':0,'N':REPORT_DATA_EVIDENCE,
           'O':'Empty report lists and recorded income/expense breakdown verified; focused API suite passed.'}
for col,value in reportlog.items(): summary.set('Run Log',f'{col}12',value)
flutterlog={'B':'RUN-20261231-09','C':DATE,'D':COMMIT,'E':'Flutter widget runner on Windows',
            'F':'Dynamic report empty/populated/filter and desktop layout','G':'QA automation',
            'H':22,'I':22,'J':0,'K':0,'L':0,'M':0,'N':FLUTTER_REPORT_EVIDENCE,
            'O':'Full Flutter suite passed, including three new report widget tests.'}
for col,value in flutterlog.items(): summary.set('Run Log',f'{col}13',value)
env={'B':'Local','C':COMMIT,'D':'Node API on 127.0.0.1, transient port',
     'E':'MongoDB 7.0 single node, disposable db','F':'Flutter test runner and Playwright Chrome on Windows',
     'G':'Two synthetic accounts and groups','H':'No staging/device parity; no production access',
     'I':'QA automation','J':'Local execution only'}
for col,value in env.items(): summary.set('Environment Matrix',f'{col}6',value)
counts=Counter(x['status'] for x in snapshot)
for ref,value in {'C6':89,'C7':counts['Pass'],'C8':counts['Fail'],'C9':counts['Blocked'],
                  'C10':counts['Not Run'],'C11':counts['Not Applicable'],'C12':0,
                  'C13':counts['Pass']/(counts['Pass']+counts['Fail']),
                  'C14':sum(x['priority'] in ('P0','P1') and x['status']!='Pass' for x in snapshot),
                  'C15':0,'C16':'Review required'}.items():
    # Preserve the existing formula; update its cached value only.
    c=summary.sheets['Execution Summary'].find(f".//{q('c')}[@r='{ref}']")
    v=c.find(q('v'))
    if v is None: v=ET.SubElement(c,q('v'))
    v.text=str(value)
    c.attrib['t']='str' if isinstance(value,str) else 'n'
summary.save()

release=Book('08_Production_Release_Checklist.xlsx')
for row in range(6,28):
    for col,value in {'F':'Blocked','G':'Unassigned','H':DATE,'I':REPORT,
                      'J':'Release gate unresolved; no sign-off or risk acceptance recorded.'}.items():
        release.set('Release Checklist',f'{col}{row}',value)
for ref,value in {'C6':22,'C7':0,'C8':0,'C9':22,'C10':0,'C11':'Hold - review required'}.items():
    c=release.sheets['Release Summary'].find(f".//{q('c')}[@r='{ref}']")
    v=c.find(q('v'))
    if v is None: v=ET.SubElement(c,q('v'))
    v.text=str(value)
    c.attrib['t']='str' if isinstance(value,str) else 'n'
release.save()

print('Case snapshot:',dict(counts))
for name in ('05_Test_Cases_and_Traceability.xlsx','06_Bug_Defect_Register.xlsx','07_Test_Execution_Summary.xlsx','08_Production_Release_Checklist.xlsx'):
    b=Book(name)
    with ZipFile(OUT/name) as z:
        assert z.testzip() is None
        for p in b.paths.values():
            saved=ET.fromstring(z.read(p))
            original=ET.fromstring(b.parts[p])
            assert len(saved.findall('.//'+q('f'))) == len(original.findall('.//'+q('f'))), (name,p,'formula count changed')
    print('Verified ZIP/XML:',OUT/name)

with ZipFile(OUT/'05_Test_Cases_and_Traceability.xlsx') as z:
    saved=ET.fromstring(z.read(cases.paths['Test Cases']))
    actual=Counter()
    for row in range(6,95):
        c=saved.find(f".//{q('c')}[@r='L{row}']")
        assert c is not None
        text=''.join(x.text or '' for x in c.iter(q('t')))
        if not text:
            v=c.find(q('v'))
            text=cases.shared[int(v.text)] if c.attrib.get('t')=='s' else v.text
        actual[text]+=1
    assert actual==counts,(actual,counts)
print('Verified 89 saved case statuses:',dict(actual))
