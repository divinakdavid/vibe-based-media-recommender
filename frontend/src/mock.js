// Sample data copied from the real API (seed data), so mock mode looks like real mode.
const data = {
 "vibes": [
  {
   "item_count": 5,
   "name": "melancholy",
   "tag_id": 4
  },
  {
   "item_count": 4,
   "name": "mystery",
   "tag_id": 2
  },
  {
   "item_count": 3,
   "name": "dark academia",
   "tag_id": 1
  },
  {
   "item_count": 2,
   "name": "cozy",
   "tag_id": 3
  }
 ],
 "media": [
  {
   "media_id": 7,
   "media_type": "song",
   "release_year": 1905,
   "title": "Clair de Lune",
   "vibes": [
    "cozy",
    "melancholy"
   ]
  },
  {
   "media_id": 6,
   "media_type": "movie",
   "release_year": 1989,
   "title": "Dead Poets Society",
   "vibes": [
    "dark academia",
    "melancholy"
   ]
  },
  {
   "media_id": 3,
   "media_type": "movie",
   "release_year": 2019,
   "title": "Knives Out",
   "vibes": [
    "cozy",
    "mystery"
   ]
  },
  {
   "media_id": 5,
   "media_type": "song",
   "release_year": 1801,
   "title": "Moonlight Sonata",
   "vibes": [
    "dark academia",
    "melancholy"
   ]
  },
  {
   "media_id": 4,
   "media_type": "podcast",
   "release_year": 2014,
   "title": "Serial",
   "vibes": [
    "mystery"
   ]
  },
  {
   "media_id": 1,
   "media_type": "book",
   "release_year": 1992,
   "title": "The Secret History",
   "vibes": [
    "dark academia",
    "melancholy",
    "mystery"
   ]
  },
  {
   "media_id": 2,
   "media_type": "tv_show",
   "release_year": 1990,
   "title": "Twin Peaks",
   "vibes": [
    "melancholy",
    "mystery"
   ]
  }
 ],
 "users": [
  {
   "user_id": 2,
   "username": "divina"
  },
  {
   "user_id": 3,
   "username": "grace"
  },
  {
   "user_id": 1,
   "username": "muskan"
  }
 ],
 "groups": [
  {
   "created_by": "grace",
   "group_name": "Spooky Season Club",
   "media_type": "podcast",
   "title": "Serial"
  },
  {
   "created_by": "grace",
   "group_name": "Spooky Season Club",
   "media_type": "tv_show",
   "title": "Twin Peaks"
  }
 ],
 "items": {
  "7": {
   "details": {
    "artist": "Debussy",
    "duration_minutes": 5.0
   },
   "media_id": 7,
   "media_type": "song",
   "release_year": 1905,
   "summary": "Quiet, dreamy piano piece.",
   "title": "Clair de Lune",
   "vibes": [
    "cozy",
    "melancholy"
   ]
  },
  "6": {
   "details": {
    "director": "Peter Weir",
    "duration_minutes": 128.0
   },
   "media_id": 6,
   "media_type": "movie",
   "release_year": 1989,
   "summary": "An English teacher inspires a boarding school.",
   "title": "Dead Poets Society",
   "vibes": [
    "dark academia",
    "melancholy"
   ]
  },
  "3": {
   "details": {
    "director": "Rian Johnson",
    "duration_minutes": 130.0
   },
   "media_id": 3,
   "media_type": "movie",
   "release_year": 2019,
   "summary": "A detective untangles a family.",
   "title": "Knives Out",
   "vibes": [
    "cozy",
    "mystery"
   ]
  },
  "5": {
   "details": {
    "artist": "Beethoven",
    "duration_minutes": 6.0
   },
   "media_id": 5,
   "media_type": "song",
   "release_year": 1801,
   "summary": "Piano sonata, first movement.",
   "title": "Moonlight Sonata",
   "vibes": [
    "dark academia",
    "melancholy"
   ]
  },
  "4": {
   "details": {
    "host": "Sarah Koenig"
   },
   "episodes": [
    {
     "duration_minutes": 41.0,
     "episode_number": 1,
     "title": "The Alibi"
    },
    {
     "duration_minutes": 52.0,
     "episode_number": 2,
     "title": "The Breakup"
    },
    {
     "duration_minutes": 46.0,
     "episode_number": 3,
     "title": "Leakin Park"
    }
   ],
   "media_id": 4,
   "media_type": "podcast",
   "release_year": 2014,
   "summary": "Investigative true crime.",
   "title": "Serial",
   "vibes": [
    "mystery"
   ]
  },
  "1": {
   "details": {
    "author": "Donna Tartt",
    "isbn": "9781400031702",
    "page_count": 559
   },
   "media_id": 1,
   "media_type": "book",
   "release_year": 1992,
   "summary": "Classics students and a murder.",
   "title": "The Secret History",
   "vibes": [
    "dark academia",
    "melancholy",
    "mystery"
   ]
  },
  "2": {
   "details": {
    "director": "David Lynch"
   },
   "episodes": [
    {
     "duration_minutes": 94.0,
     "episode_number": 1,
     "season_number": 1,
     "title": "Pilot"
    },
    {
     "duration_minutes": 47.0,
     "episode_number": 2,
     "season_number": 1,
     "title": "Traces to Nowhere"
    },
    {
     "duration_minutes": 47.0,
     "episode_number": 1,
     "season_number": 2,
     "title": "May the Giant Be with You"
    }
   ],
   "media_id": 2,
   "media_type": "tv_show",
   "release_year": 1990,
   "summary": "A strange small-town mystery.",
   "title": "Twin Peaks",
   "vibes": [
    "melancholy",
    "mystery"
   ]
  }
 },
 "similar": {
  "7": [
   {
    "media_id": 6,
    "media_type": "movie",
    "release_year": 1989,
    "shared_tags": 1,
    "title": "Dead Poets Society"
   },
   {
    "media_id": 3,
    "media_type": "movie",
    "release_year": 2019,
    "shared_tags": 1,
    "title": "Knives Out"
   },
   {
    "media_id": 1,
    "media_type": "book",
    "release_year": 1992,
    "shared_tags": 1,
    "title": "The Secret History"
   },
   {
    "media_id": 2,
    "media_type": "tv_show",
    "release_year": 1990,
    "shared_tags": 1,
    "title": "Twin Peaks"
   }
  ],
  "6": [
   {
    "media_id": 5,
    "media_type": "song",
    "release_year": 1801,
    "shared_tags": 2,
    "title": "Moonlight Sonata"
   },
   {
    "media_id": 1,
    "media_type": "book",
    "release_year": 1992,
    "shared_tags": 2,
    "title": "The Secret History"
   },
   {
    "media_id": 7,
    "media_type": "song",
    "release_year": 1905,
    "shared_tags": 1,
    "title": "Clair de Lune"
   },
   {
    "media_id": 2,
    "media_type": "tv_show",
    "release_year": 1990,
    "shared_tags": 1,
    "title": "Twin Peaks"
   }
  ],
  "3": [
   {
    "media_id": 7,
    "media_type": "song",
    "release_year": 1905,
    "shared_tags": 1,
    "title": "Clair de Lune"
   },
   {
    "media_id": 4,
    "media_type": "podcast",
    "release_year": 2014,
    "shared_tags": 1,
    "title": "Serial"
   },
   {
    "media_id": 1,
    "media_type": "book",
    "release_year": 1992,
    "shared_tags": 1,
    "title": "The Secret History"
   },
   {
    "media_id": 2,
    "media_type": "tv_show",
    "release_year": 1990,
    "shared_tags": 1,
    "title": "Twin Peaks"
   }
  ],
  "5": [
   {
    "media_id": 6,
    "media_type": "movie",
    "release_year": 1989,
    "shared_tags": 2,
    "title": "Dead Poets Society"
   },
   {
    "media_id": 1,
    "media_type": "book",
    "release_year": 1992,
    "shared_tags": 2,
    "title": "The Secret History"
   },
   {
    "media_id": 2,
    "media_type": "tv_show",
    "release_year": 1990,
    "shared_tags": 1,
    "title": "Twin Peaks"
   }
  ],
  "4": [
   {
    "media_id": 3,
    "media_type": "movie",
    "release_year": 2019,
    "shared_tags": 1,
    "title": "Knives Out"
   },
   {
    "media_id": 1,
    "media_type": "book",
    "release_year": 1992,
    "shared_tags": 1,
    "title": "The Secret History"
   },
   {
    "media_id": 2,
    "media_type": "tv_show",
    "release_year": 1990,
    "shared_tags": 1,
    "title": "Twin Peaks"
   }
  ],
  "1": [
   {
    "media_id": 6,
    "media_type": "movie",
    "release_year": 1989,
    "shared_tags": 2,
    "title": "Dead Poets Society"
   },
   {
    "media_id": 5,
    "media_type": "song",
    "release_year": 1801,
    "shared_tags": 2,
    "title": "Moonlight Sonata"
   },
   {
    "media_id": 2,
    "media_type": "tv_show",
    "release_year": 1990,
    "shared_tags": 2,
    "title": "Twin Peaks"
   },
   {
    "media_id": 7,
    "media_type": "song",
    "release_year": 1905,
    "shared_tags": 1,
    "title": "Clair de Lune"
   },
   {
    "media_id": 3,
    "media_type": "movie",
    "release_year": 2019,
    "shared_tags": 1,
    "title": "Knives Out"
   },
   {
    "media_id": 4,
    "media_type": "podcast",
    "release_year": 2014,
    "shared_tags": 1,
    "title": "Serial"
   }
  ],
  "2": [
   {
    "media_id": 1,
    "media_type": "book",
    "release_year": 1992,
    "shared_tags": 2,
    "title": "The Secret History"
   },
   {
    "media_id": 7,
    "media_type": "song",
    "release_year": 1905,
    "shared_tags": 1,
    "title": "Clair de Lune"
   },
   {
    "media_id": 6,
    "media_type": "movie",
    "release_year": 1989,
    "shared_tags": 1,
    "title": "Dead Poets Society"
   },
   {
    "media_id": 3,
    "media_type": "movie",
    "release_year": 2019,
    "shared_tags": 1,
    "title": "Knives Out"
   },
   {
    "media_id": 5,
    "media_type": "song",
    "release_year": 1801,
    "shared_tags": 1,
    "title": "Moonlight Sonata"
   },
   {
    "media_id": 4,
    "media_type": "podcast",
    "release_year": 2014,
    "shared_tags": 1,
    "title": "Serial"
   }
  ]
 },
 "tracked": {
  "2": [
   {
    "media_id": 3,
    "media_status": "in_progress",
    "media_type": "movie",
    "title": "Knives Out"
   }
  ],
  "3": [
   {
    "media_id": 2,
    "media_status": "want_to_consume",
    "media_type": "tv_show",
    "title": "Twin Peaks"
   }
  ],
  "1": [
   {
    "media_id": 1,
    "media_status": "finished",
    "media_type": "book",
    "title": "The Secret History"
   }
  ]
 },
 "recs": {
  "2": [],
  "3": [],
  "1": [
   {
    "matching_tags": 2,
    "media_id": 6,
    "media_type": "movie",
    "title": "Dead Poets Society"
   },
   {
    "matching_tags": 2,
    "media_id": 5,
    "media_type": "song",
    "title": "Moonlight Sonata"
   },
   {
    "matching_tags": 2,
    "media_id": 2,
    "media_type": "tv_show",
    "title": "Twin Peaks"
   },
   {
    "matching_tags": 1,
    "media_id": 7,
    "media_type": "song",
    "title": "Clair de Lune"
   },
   {
    "matching_tags": 1,
    "media_id": 3,
    "media_type": "movie",
    "title": "Knives Out"
   },
   {
    "matching_tags": 1,
    "media_id": 4,
    "media_type": "podcast",
    "title": "Serial"
   }
  ]
 },
 "friends": {
  "2": [
   {
    "media_id": 1,
    "media_type": "book",
    "recommended_by": "muskan",
    "title": "The Secret History"
   }
  ],
  "3": [
   {
    "media_id": 1,
    "media_type": "book",
    "recommended_by": "muskan",
    "title": "The Secret History"
   }
  ],
  "1": []
 }
}

// Tiny fake server: answers the same URLs as the Flask API, from the data above.
// Only the sample data is searched, so it ignores anything it doesn't know.
export async function mock(path) {
  const url = new URL(path, 'http://mock')
  const p = url.pathname
  const q = url.searchParams

  if (p === '/api/vibes') return data.vibes
  if (p === '/api/users') return data.users
  if (p === '/api/groups') return data.groups

  if (p === '/api/media') {
    const vibes = q.getAll('vibe')
    const type = q.get('type')
    const text = (q.get('q') || '').toLowerCase()
    return data.media
      .map(m => ({ ...m, matched: m.vibes.filter(v => vibes.includes(v)).length }))
      .filter(m => (!vibes.length || m.matched > 0)
        && (!type || m.media_type === type)
        && m.title.toLowerCase().includes(text))
      .sort((a, b) => b.matched - a.matched || a.title.localeCompare(b.title))
  }

  let m
  if ((m = p.match(/^\/api\/media\/(\d+)\/similar$/))) return data.similar[m[1]] || []
  if ((m = p.match(/^\/api\/media\/(\d+)$/))) {
    if (!data.items[m[1]]) throw new Error('not found')
    return data.items[m[1]]
  }
  if ((m = p.match(/^\/api\/users\/(\d+)\/tracked$/))) return data.tracked[m[1]] || []
  if ((m = p.match(/^\/api\/users\/(\d+)\/recommendations$/))) return data.recs[m[1]] || []
  if ((m = p.match(/^\/api\/users\/(\d+)\/friends-picks$/))) return data.friends[m[1]] || []

  throw new Error('Mock has no answer for ' + path)
}
