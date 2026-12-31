#!/usr/bin/env python3
"""Settings editor/save/sync simulator for the mandatory gate.

Why this exists: Connect IQ simulator Properties.setValue() writes the
watch-side property store directly. It does NOT simulate the phone
settings editor, whole-form validation, settings sync to the watch, or
a corrupted .SET file. v1.0.15 device evidence (E01, key blank after
save/reopen despite fresh property IDs) is exactly a failure in that
un-simulated layer, so the gate now models it explicitly.

This is a model, not Garmin proof: each scenario states the editor /
sync outcome being simulated (whole-form reject, field reject, blank
readback, partial sync, sync failure, corrupted SET) and asserts what
the watch-side properties and reopen readback would then be, plus that
the shipped schema/defaults cannot themselves trigger the poison path.
Garmin's actual editor behavior remains unverified without a device.
"""
import copy
import json
import re
import sys

# Characters alphaNumeric editors are reported to reject/strip. Comma
# and space are kept: upstream defaults contain them and saved.
REJECTED = set('#\\<>&%+')
SAFE = re.compile(r'^[A-Za-z0-9 ,]*$')
KEY = '0123456789abcdef0123456789abcdef'
LOC_COMMA = '37.66141,-122.41904'
LOC_SPACE = '37.66141 -122.41904'
COLORS = ('000000 ff6600 000000 000000 ff6600 000000 cc5200 '
          'e65c00 000000 cc5200 cc5200 cc5200 cc5200')
COLORS_HASH = ('#000000 #ff6600 #000000 #000000 #ff6600 #000000 '
               '#cc5200 #e65c00 #000000 #cc5200 #cc5200 #cc5200 #cc5200')


def field_error(schema, key, value):
    """Editor validation for one field. Returns error string or None."""
    x = schema[key]
    if x['valueType'] == 'string':
        if not isinstance(value, str):
            return 'type'
        if x['configMaxLength'] and len(value) > x['configMaxLength']:
            return 'maxLength'
        if any(c in REJECTED for c in value):
            return 'rejected-char'
    elif x['valueType'] == 'number':
        if not isinstance(value, int) or isinstance(value, bool):
            return 'type'
        opts = [o['value'] for o in x.get('configOptions') or []]
        if opts and value not in opts:
            return 'not-in-list'
    elif x['valueType'] == 'boolean':
        if not isinstance(value, bool):
            return 'type'
    return None


class Editor:
    """Phone editor + sync + watch SET, with failure injection.

    watch: current watch-side properties (the .SET contents).
    mode:  whole-form | field | blank-strings
    sync:  ok | fail | partial:<key,...> (only listed keys land)
    """

    def __init__(self, schema, watch=None, mode='whole-form', sync='ok'):
        self.schema = schema
        self.watch = {k: copy.deepcopy(x['defaultValue'])
                      for k, x in schema.items()}
        if watch:
            self.watch.update(copy.deepcopy(watch))
        self.mode = mode
        self.sync = sync

    def reopen(self):
        """What the editor shows on reopen: watch values read back."""
        return copy.deepcopy(self.watch)

    def save(self, edits):
        """User edits fields in the form and taps SAVE.

        The form carries every field: edited values plus current
        readback for untouched fields, so a poisoned untouched field
        is part of the submitted form.
        Returns (accepted, errors dict).
        """
        form = self.reopen()
        form.update(copy.deepcopy(edits))
        errors = {}
        for k, v in form.items():
            if k not in self.schema:
                continue  # unknown legacy SET entry, not in form schema
            e = field_error(self.schema, k, v)
            if e:
                errors[k] = e
        if errors and self.mode == 'whole-form':
            return False, errors  # nothing lands, readback unchanged
        landed = dict(form)
        if errors and self.mode == 'field':
            for k in errors:
                landed[k] = self.watch.get(k)
        if self.mode == 'blank-strings':
            for k, x in self.schema.items():
                if x['valueType'] == 'string':
                    landed[k] = ''
        if self.sync == 'fail':
            return False, {'_sync': 'failed'}
        if self.sync.startswith('partial:'):
            only = set(self.sync.split(':', 1)[1].split(','))
            landed = {k: v for k, v in landed.items() if k in only}
            merged = dict(self.watch)
            merged.update(landed)
            landed = merged
        self.watch = landed
        return True, errors


def check(name, cond, detail=''):
    print(f"SETTINGS_SIM {'PASS' if cond else 'FAIL'} {name} {detail}")
    if not cond:
        raise AssertionError(f'{name} {detail}')


def main(path):
    d = json.load(open(path))
    schema = {x['key']: x for x in d['settings']}
    assert len(schema) == 85, len(schema)

    # Schema/defaults cannot poison their own form.
    for k, x in schema.items():
        e = field_error(schema, k, x['defaultValue'])
        check(f'default-valid:{k}', e is None, str(e))

    base = {'weatherProvider': 1, 'owmApiKeyV2': '',
            'owmLocationOverrideV2': ''}

    # 1. Happy path: provider+key+location save, reopen readback exact.
    ed = Editor(schema, base)
    ok, err = ed.save({'owmApiKeyV2': KEY, 'owmLocationOverrideV2': LOC_COMMA})
    r = ed.reopen()
    check('save-reopen-key-location', ok and r['owmApiKeyV2'] == KEY
          and r['owmLocationOverrideV2'] == LOC_COMMA, str(err))

    # 2. Space location (comma may be editor-hostile) saves exact.
    ed = Editor(schema, base)
    ok, _ = ed.save({'owmApiKeyV2': KEY, 'owmLocationOverrideV2': LOC_SPACE})
    check('save-reopen-space-location', ok
          and ed.reopen()['owmLocationOverrideV2'] == LOC_SPACE)

    # 3. Whole-form poison: untouched legacy '#' color in form rejects
    #    the entire save; key edit never lands; reopen blank. This is
    #    the v1.0.13/14 hypothesis, now reproducible in the gate.
    ed = Editor(schema, {**base, 'colorOverrideV2': COLORS_HASH})
    ok, err = ed.save({'owmApiKeyV2': KEY})
    check('whole-form-poison-rejects-key', not ok
          and err.get('colorOverrideV2') == 'rejected-char'
          and ed.reopen()['owmApiKeyV2'] == '', str(err))

    # 4. Same poison, field-only editor: key lands, color reverts.
    ed = Editor(schema, {**base, 'colorOverrideV2': COLORS_HASH},
                mode='field')
    ok, _ = ed.save({'owmApiKeyV2': KEY})
    check('field-reject-key-lands', ok
          and ed.reopen()['owmApiKeyV2'] == KEY
          and ed.reopen()['colorOverrideV2'] == COLORS_HASH)

    # 5. Fresh-ID bypass: poison sits under an unknown legacy key not
    #    in the form schema, so it cannot reject the save.
    ed = Editor(schema, {**base, 'colorOverride': COLORS_HASH,
                         'owmApiKey': 'oldkey'})
    ok, err = ed.save({'owmApiKeyV2': KEY})
    check('legacy-unknown-key-no-poison', ok
          and ed.reopen()['owmApiKeyV2'] == KEY, str(err))

    # 6. Blank-strings editor bug: save accepted, every string blank
    #    on reopen (matches device symptom class).
    ed = Editor(schema, base, mode='blank-strings')
    ok, _ = ed.save({'owmApiKeyV2': KEY, 'owmLocationOverrideV2': LOC_SPACE})
    r = ed.reopen()
    check('blank-readback', ok and r['owmApiKeyV2'] == ''
          and r['owmLocationOverrideV2'] == '')

    # 7. Sync failure: form valid, watch unchanged, reopen blank.
    ed = Editor(schema, base, sync='fail')
    ok, err = ed.save({'owmApiKeyV2': KEY})
    check('sync-failure-unchanged', not ok
          and ed.reopen()['owmApiKeyV2'] == '', str(err))

    # 8. Partial sync: provider lands, key does not (E01 on watch).
    ed = Editor(schema, {'weatherProvider': 0, 'owmApiKeyV2': ''},
                sync='partial:weatherProvider')
    ok, _ = ed.save({'weatherProvider': 1, 'owmApiKeyV2': KEY})
    r = ed.reopen()
    check('partial-sync-provider-only', ok and r['weatherProvider'] == 1
          and r['owmApiKeyV2'] == '')

    # 9. Corrupted SET: wrong types already on watch. Editor readback
    #    shows them; whole-form save rejects until fields are fixed.
    ed = Editor(schema, {'weatherProvider': '1', 'owmApiKeyV2': 42,
                         'owmRefreshInterval': '900'})
    ok, err = ed.save({'owmApiKeyV2': KEY})
    check('corrupt-set-blocks-save', not ok
          and err.get('weatherProvider') == 'type'
          and err.get('owmRefreshInterval') == 'type', str(err))
    ok, err = ed.save({'weatherProvider': 1, 'owmApiKeyV2': KEY,
                       'owmRefreshInterval': 900})
    check('corrupt-set-fixed-by-edit', ok
          and ed.reopen()['owmApiKeyV2'] == KEY, str(err))

    # 10. Invalid values rejected whole-form: provider/line/interval
    #     not in list, overlong key, bad chars in formats/colors.
    invalid = [
        ('weatherProvider', 99), ('weatherLine1Shows', 999),
        ('weatherLine2Shows', 999), ('owmRefreshInterval', 0),
        ('owmRefreshInterval', -900), ('owmApiKeyV2', 'k' * 65),
        ('owmApiKeyV2', 'abc#def'), ('weatherFormat1', 'o<c'),
        ('colorOverrideV2', COLORS_HASH),
        ('owmLocationOverrideV2', 'x' * 33),
    ]
    for k, v in invalid:
        ed = Editor(schema, base)
        ok, err = ed.save({k: v, 'owmApiKeyV2': KEY} if k != 'owmApiKeyV2'
                          else {k: v})
        check(f'invalid-rejected:{k}={str(v)[:18]}', not ok and k in err,
              str(err))

    # 11. Changing every category in one save, reopen exact.
    edits = {
        'weatherProvider': 2, 'owmApiKeyV2': KEY,
        'owmLocationOverrideV2': LOC_SPACE,
        'weatherLine1Shows': 79, 'weatherLine2Shows': 77,
        'colorTheme': 31, 'nightColorTheme': 30,
        'colorOverrideV2': COLORS, 'colorOverride2V2': COLORS,
        'weatherFormat1': 'o, c', 'weatherFormat2': 'p, x',
        'dateCustomFormat': 'o n d', 'tzName1': 'UTC',
        'owmRefreshInterval': 1800, 'fontSize': 1,
        'sunriseFieldShows': 55, 'sunsetFieldShows': 36,
        'uvIndexClearSky': True,
    }
    ed = Editor(schema, base)
    ok, err = ed.save(edits)
    r = ed.reopen()
    check('all-categories-save-reopen', ok
          and all(r[k] == v for k, v in edits.items()), str(err))

    # 12. Visual-only save leaves weather fields untouched.
    ed = Editor(schema, {**base, 'owmApiKeyV2': KEY})
    ok, _ = ed.save({'colorTheme': 12, 'fontSize': 0})
    r = ed.reopen()
    check('visual-only-keeps-key', ok and r['owmApiKeyV2'] == KEY
          and r['colorTheme'] == 12)

    # 13. Provider switch alone does not clear key/location.
    ed = Editor(schema, {**base, 'owmApiKeyV2': KEY,
                         'owmLocationOverrideV2': LOC_SPACE})
    ok, _ = ed.save({'weatherProvider': 0})
    r = ed.reopen()
    check('provider-switch-keeps-key', ok and r['owmApiKeyV2'] == KEY)

    print('settings save simulator ok: editor/sync/SET failure modes '
          'reproduced; schema defaults cannot poison form')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1] if len(sys.argv) > 1
                  else 'out/fixed-settings.json'))
