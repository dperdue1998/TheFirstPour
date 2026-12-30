import json,sys
from pathlib import Path
from jsonschema import Draft202012Validator, FormatChecker
base=Path(__file__).parent
schema=json.loads((base/'edition.schema.json').read_text())
Draft202012Validator.check_schema(schema)
validator=Draft202012Validator(schema,format_checker=FormatChecker())
def validate(content):
    validator.validate(content)
    ids=set()
    for section in content['sections']:
        for story in section['stories']:
            if story['story_id'] in ids: raise ValueError('Duplicate story ID: '+story['story_id'])
            ids.add(story['story_id'])
            if story['kind']=='news' and not any(c.get('published_date') or c.get('published_at') for c in story['citations']):
                raise ValueError('News requires a dated citation')
if __name__=='__main__':
    validate(json.loads(Path(sys.argv[1]).read_text()))
    print('Edition contract validated')
