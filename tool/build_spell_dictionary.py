"""Regenerates assets/dictionaries/en_words.txt (the screenplay spell checker's
word list) and en_common.txt (frequency order, used to rank suggestions).

Run from the repo root:

    python tool/build_spell_dictionary.py

Sources, both permissively licensed and safe to redistribute inside the app:

  * hermitdave/FrequencyWords (MIT) -- word frequencies from the OpenSubtitles
    2016 corpus. Subtitles are dialogue, so this ranks the vocabulary a
    screenplay actually uses rather than the vocabulary of newspapers.
  * dwyl/english-words (Unlicense / public domain) -- words_alpha.txt, used
    only as a validity filter.

Neither list alone works. The frequency list contains names, OCR garbage and
misspellings people genuinely type; words_alpha contains 370k entries
including archaic words that are indistinguishable from common typos
("wich", "untill", "calender"). The intersection, minus an explicit
misspelling blocklist and plus the informal spellings dialogue relies on, is
what ships.
"""

import os
import sys
import urllib.request

FREQ_URL = ('https://raw.githubusercontent.com/hermitdave/FrequencyWords/'
            'master/content/2016/en/en_full.txt')
WORDS_URL = ('https://raw.githubusercontent.com/dwyl/english-words/'
             'master/words_alpha.txt')

# Frequency floor. At 20 occurrences in the subtitle corpus the list is ~64k
# words: low enough to keep ordinary vocabulary, high enough that one-off OCR
# noise never becomes a word the checker silently accepts.
MIN_COUNT = 20

# Kept in frequency order to rank spelling suggestions; beyond a few thousand
# words the ranking stops mattering.
COMMON_COUNT = 8000

# Real words in both sources that are also how people misspell something else.
# Left in, the checker would stay silent on the most common typos there are.
MISSPELLINGS = """
wich untill calender accomodate alot arguement beleive occured recieve
seperate definately independant occurence neccessary basicly buisness
carribean cemetary collegue commited concious dilemna embarass enviroment
existance experiance foriegn goverment gaurd harrass hieght humourous
independance intergrate knowlege liason maintainance manoeuver millenium
noticable ocasion occassion parliment perseverance persistant posession
prefered priviledge propoganda publically questionaire recieved refered
relevent restaraunt rythm secretery sieze similiar succesful supercede
suprise tendancy threshhold tommorow tounge truely unfortunatly
untill vaccuum wierd writen begining recomend rember
""".split()

# Spellings a screenplay's dialogue is written in that a dictionary built from
# formal English drops, plus the vocabulary of the format itself.
ADDITIONS = """
gonna wanna gotta gimme lemme kinda sorta outta dunno c'mon cmon yeah yep
nope nah huh uh um umm uhh hmm mmm shh shhh ah aah ha haha heh oh ooh whoa
woah ugh eh ow ouch yikes wow hey hiya okay ok ya y'know goin doin comin
lookin talkin somethin nothin nothin' ain't gotcha alright aight
int ext pov vo os cont'd contd b.g. bg fx sfx vfx supers super montage
intercut flashback flashforward voiceover offscreen steadicam dolly
crossfade cutaway match smash dissolve fade beat prelap sotto adlib
matte greenscreen foley diegetic anamorphic
smartphone cellphone laptop webcam wifi email online offline username
password download upload selfie livestream podcast smartwatch
""".split()

CONTRACTIONS_NOTE = ("Contractions are handled in Dart by "
                     "ScreenplaySpellChecker, not stored here.")


def fetch(url, cache_name):
    cache = os.path.join(os.path.dirname(__file__), '.cache', cache_name)
    if os.path.exists(cache):
        with open(cache, encoding='utf-8', errors='replace') as handle:
            return handle.read()
    os.makedirs(os.path.dirname(cache), exist_ok=True)
    print('downloading %s' % url)
    with urllib.request.urlopen(url) as response:
        text = response.read().decode('utf-8', errors='replace')
    with open(cache, 'w', encoding='utf-8') as handle:
        handle.write(text)
    return text


def main():
    valid = set(fetch(WORDS_URL, 'words_alpha.txt').split())

    ranked = []
    for line in fetch(FREQ_URL, 'en_full.txt').splitlines():
        parts = line.split()
        if len(parts) != 2:
            continue
        word, count = parts[0], int(parts[1])
        if count < MIN_COUNT:
            break
        ranked.append(word)

    blocked = set(MISSPELLINGS)
    words = {w for w in ranked if w in valid and w not in blocked}
    words.update(w.lower() for w in ADDITIONS)
    words = {w for w in words if len(w) > 1 or w in ('a', 'i')}

    common = [w for w in ranked if w in words][:COMMON_COUNT]

    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out_dir = os.path.join(root, 'assets', 'dictionaries')
    os.makedirs(out_dir, exist_ok=True)

    # Sorted, one per line: the app binary-searches this file in place rather
    # than building a 64k-entry Set at startup.
    words_path = os.path.join(out_dir, 'en_words.txt')
    with open(words_path, 'w', encoding='utf-8', newline='\n') as handle:
        handle.write('\n'.join(sorted(words)))
        handle.write('\n')

    common_path = os.path.join(out_dir, 'en_common.txt')
    with open(common_path, 'w', encoding='utf-8', newline='\n') as handle:
        handle.write('\n'.join(common))
        handle.write('\n')

    print('%s: %d words (%.0f KB)'
          % (words_path, len(words), os.path.getsize(words_path) / 1024))
    print('%s: %d words (%.0f KB)'
          % (common_path, len(common), os.path.getsize(common_path) / 1024))
    print(CONTRACTIONS_NOTE)
    return 0


if __name__ == '__main__':
    sys.exit(main())
