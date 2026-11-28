#!/usr/bin/env python3
"""Extrage tabelele de comenzi vocale și auto-etichetare din sursa Kotlin (Lexicon.kt) în shared/lexicon.json,
pe care îl folosește aplicația iOS; ro și en (tabele proprii) sunt scrise aici, identic cu VoiceCommands/AutoTagger."""
import json, re, sys
src = open('app/src/main/java/tf/trom/mindstorm/core/Lexicon.kt', encoding='utf-8').read()
keys = ['triggers', 'important', 'principle', 'trial', 'decision', 'action', 'question', 'risk', 'starters']
out = {}
for m in re.finditer(r'^\s*"([a-z]{2,3})" to e\((.*)\),?\s*$', src, re.M):
    strs = re.findall(r'"((?:[^"\\]|\\.)*)"', m.group(2))
    assert len(strs) == 9, (m.group(1), len(strs))
    out[m.group(1)] = {k: [x.strip() for x in v.replace('\\$', '$').split('|') if x.strip()] for k, v in zip(keys, strs)}
assert len(out) == 25, len(out)
voice = {k: {f: v[f] for f in keys[:8]} for k, v in out.items()}
auto = {k: {**{f: v[f] for f in keys[1:8]}, 'starters': v['starters'], 'wholeWord': True} for k, v in out.items()}
voice['ro'] = dict(triggers=['marcaj', 'marcheaza', 'noteaza', 'eticheta'], important=['foarte important', 'important', 'esential'],
    principle=['de principiu', 'principiu'], trial=['idee de proba', 'de proba', 'proba', 'experiment'], decision=['decizie'],
    action=['actiune', 'sarcina'], question=['intrebare'], risk=['risc'])
voice['en'] = dict(triggers=['mark', 'tag', 'flag'], important=['very important', 'important', 'essential'],
    principle=['in principle', 'principle'], trial=['trial idea', 'test idea', 'trial', 'experiment'], decision=['decision'],
    action=['action', 'task'], question=['question'], risk=['risk'])
auto['ro'] = dict(important=["important", "esential", "critic", "urgent", "prioritar", "obligatoriu", "neaparat", "vital", "major", "cheie"],
    principle=["in principiu", "de principiu", "principiul", "regula", "politica", "valori", "strategi", "intotdeauna", "niciodata", "directia"],
    trial=["idee", "putem incerca", "sa incercam", "ce ar fi daca", "ce-ar fi daca", "experiment", "pilot", "prototip", "ipoteza", "poate ar", "am putea", "test"],
    decision=["am decis", "decidem", "s-a hotarat", "hotarat", "aprobat", "decizie", "suntem de acord", "ramane asa"],
    action=["trebuie sa", "se ocupa", "pana vineri", "pana luni", "pana la", "termen", "sarcina", "actiune", "responsabil", "voi face", "va face", "preia"],
    question=["intrebare", "nu stim", "nu e clar"], risk=["risc", "pericol", "blocaj", "intarziere", "problema", "amenintare"],
    starters=["cine", "cand", "cum", "de ce", "unde", "oare", "cat ", "cati", "care"], wholeWord=False)
auto['en'] = dict(important=["important", "essential", "critical", "urgent", "priority", "mandatory", "must", "vital", "major", "key "],
    principle=["in principle", "as a principle", "principle", "rule of", "policy", "values", "strategy", "always", "never", "direction"],
    trial=["idea", "we could try", "let's try", "what if", "experiment", "pilot", "prototype", "hypothesis", "maybe we", "test"],
    decision=["we decided", "we decide", "agreed", "approved", "decision", "settled", "let's go with"],
    action=["need to", "needs to", "will take care", "by friday", "by monday", "by the end", "deadline", "task", "action", "responsible", "i will", "will do", "takes over"],
    question=["question", "we don't know", "not clear"], risk=["risk", "danger", "blocker", "delay", "problem", "threat"],
    starters=["who", "when", "how", "why", "where", "what", "which", "can we", "should we", "do we"], wholeWord=False)
assert len(voice) == 27 and len(auto) == 27
new = json.dumps({'voice': voice, 'auto': auto}, ensure_ascii=False, indent=1, sort_keys=True) + '\n'
if '--check' in sys.argv:
    assert open('shared/lexicon.json', encoding='utf-8').read() == new, 'shared/lexicon.json nu e la zi: rulează tools/build-lexicon.py'
else:
    open('shared/lexicon.json', 'w', encoding='utf-8').write(new)
print('ok', len(voice))
