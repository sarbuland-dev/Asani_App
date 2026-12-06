-- D-97: breaks in a day's timing (lunch any day, Jumma on Friday) are checked and kept; clinic hours accept them too.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;

select plan(15);

-- no breaks: the shape is as before
select is(private.clean_schedule('{"mon": {"start": "10:00", "end": "18:00"}}'::jsonb) -> 'mon', '{"start": "10:00", "end": "18:00"}'::jsonb, 'a day without breaks is unchanged');
select is(private.clean_schedule('{"mon": {"start": "10:00", "end": "18:00"}}'::jsonb) -> 'tue', 'null'::jsonb, 'a missing day is off');

-- lunch on a normal day
select is(private.clean_schedule('{"mon": {"start": "10:00", "end": "18:00", "breaks": [{"kind": "lunch", "start": "13:00", "end": "14:00"}]}}'::jsonb) -> 'mon' -> 'breaks',
          '[{"kind": "lunch", "start": "13:00", "end": "14:00"}]'::jsonb, 'lunch is kept');

-- Friday: Jumma and lunch, touching
select is(jsonb_array_length(private.clean_schedule('{"fri": {"start": "10:00", "end": "21:00", "breaks": [{"kind": "jumma", "start": "13:00", "end": "14:00"}, {"kind": "lunch", "start": "14:00", "end": "15:00"}]}}'::jsonb) -> 'fri' -> 'breaks'),
          2, 'Friday keeps Jumma and lunch (they may touch)');

-- rules
select throws_ok($$ select private.clean_schedule('{"mon": {"start": "10:00", "end": "18:00", "breaks": [{"kind": "jumma", "start": "13:00", "end": "14:00"}]}}'::jsonb) $$,
                 'P0001', 'invalid-argument', 'Jumma only on Friday');
select throws_ok($$ select private.clean_schedule('{"fri": {"start": "10:00", "end": "21:00", "breaks": [{"kind": "jumma", "start": "13:00", "end": "14:30"}, {"kind": "lunch", "start": "14:00", "end": "15:00"}]}}'::jsonb) $$,
                 'P0001', 'invalid-argument', 'Lunch overlaps Jumma');
select throws_ok($$ select private.clean_schedule('{"mon": {"start": "10:00", "end": "18:00", "breaks": [{"kind": "lunch", "start": "13:00", "end": "13:20"}]}}'::jsonb) $$,
                 'P0001', 'invalid-argument', 'a break is at least 30 minutes');
select throws_ok($$ select private.clean_schedule('{"mon": {"start": "10:00", "end": "18:00", "breaks": [{"kind": "lunch", "start": "10:00", "end": "11:00"}]}}'::jsonb) $$,
                 'P0001', 'invalid-argument', 'a break may not start at the start of the day');
select throws_ok($$ select private.clean_schedule('{"mon": {"start": "10:00", "end": "18:00", "breaks": [{"kind": "lunch", "start": "17:00", "end": "18:00"}]}}'::jsonb) $$,
                 'P0001', 'invalid-argument', 'a break may not end at the end of the day');
select throws_ok($$ select private.clean_schedule('{"mon": {"start": "10:00", "end": "18:00", "breaks": [{"kind": "lunch", "start": "12:00", "end": "13:00"}, {"kind": "lunch", "start": "14:00", "end": "15:00"}]}}'::jsonb) $$,
                 'P0001', 'invalid-argument', 'one lunch a day');
select throws_ok($$ select private.clean_schedule('{"mon": {"start": "10:00", "end": "18:00", "breaks": [{"kind": "tea", "start": "12:00", "end": "13:00"}]}}'::jsonb) $$,
                 'P0001', 'invalid-argument', 'unknown kind');
select throws_ok($$ select private.clean_schedule('{"mon": {"start": "10:00", "end": "18:00", "breaks": "lunch"}}'::jsonb) $$,
                 'P0001', 'invalid-argument', 'breaks must be a list');

-- clinic hours carry breaks too
select ok(private.valid_clinic_hours('{"mon": {"start": "09:00", "end": "21:00", "breaks": [{"kind": "lunch", "start": "13:00", "end": "14:00"}]}}'::jsonb), 'clinic hours with a lunch break are valid');
select ok(not private.valid_clinic_hours('{"mon": {"start": "09:00", "end": "21:00", "breaks": [{"kind": "jumma", "start": "13:00", "end": "14:00"}]}}'::jsonb), 'clinic hours: Jumma on Monday is not valid');
select ok(private.valid_clinic_hours('{"mon": {"start": "09:00", "end": "21:00"}, "sun": null}'::jsonb), 'clinic hours without breaks still valid');

select * from finish();
rollback;
