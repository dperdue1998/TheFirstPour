from copy import deepcopy
import json, unittest
from pathlib import Path
from jsonschema import ValidationError
from validate import validate
sample=json.loads(Path(__file__).with_name('sample.edition.json').read_text())
def with_story():
    s=deepcopy(sample)
    s['sections'][0]['stories']=[dict(story_id='test-story',category='ai',headline='Synthetic test',kind='news',verification='context',freshness='0-24h',summary='Test only',why_it_matters='Validation fixture',citations=[dict(publisher='Example',title='Fixture',url='https://example.org/test',published_date='2026-12-29',accessed_at='2026-12-29T11:00:00Z')])]
    return s
class ContractTests(unittest.TestCase):
    def test_fixture(self): validate(sample)
    def test_story(self): validate(with_story())
    def test_wrong_order(self):
        s=deepcopy(sample); s['sections'][0],s['sections'][1]=s['sections'][1],s['sections'][0]
        with self.assertRaises(ValidationError):validate(s)
    def test_private_fields(self):
        s=deepcopy(sample); s['private_notes']='private'
        with self.assertRaises(ValidationError):validate(s)
    def test_missing_source(self):
        s=with_story(); s['sections'][0]['stories'][0]['citations']=[]
        with self.assertRaises(ValidationError):validate(s)
    def test_undated_news(self):
        s=with_story(); del s['sections'][0]['stories'][0]['citations'][0]['published_date']
        with self.assertRaises(ValueError):validate(s)
    def test_duplicate_story(self):
        s=with_story(); s['sections'][1]['stories']=deepcopy(s['sections'][0]['stories'])
        with self.assertRaises(ValueError):validate(s)
    def test_invalid_date(self):
        s=deepcopy(sample); s['issue_date']='2026-02-30'
        with self.assertRaises(ValidationError):validate(s)
    def test_empty_without_coverage(self):
        s=deepcopy(sample); del s['sections'][0]['coverage_note']
        with self.assertRaises(ValidationError):validate(s)
if __name__=='__main__':unittest.main(verbosity=2)
