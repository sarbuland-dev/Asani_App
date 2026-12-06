-- D-97: breaks in a day's timing (lunch on any day, Jumma on Friday). Information for the queue and the apps:
--   {"fri": {"start": "10:00", "end": "21:00", "breaks": [{"kind": "jumma", "start": "13:00", "end": "14:00"},
--                                                          {"kind": "lunch", "start": "14:00", "end": "15:00"}]}}
-- A day without "breaks" works as before. Rules (checked here, the apps show the same messages):
--   kind is lunch or jumma; jumma only on Friday; at most 2 breaks on Friday and 1 on other days; each break is
--   at least 30 minutes, inside the day's hours (it may not touch the start or the end); breaks do not overlap
--   (they may touch).

create or replace function private.clean_breaks(p_day text, p_start text, p_end text, p_breaks jsonb) returns jsonb
language plpgsql immutable set search_path = '' as $$
declare
  b jsonb; n int := 0; kinds text[] := '{}';
  s int; e int; lo int := private.hhmm_minutes(p_start); hi int := private.hhmm_minutes(p_end);
  out jsonb := '[]';
  i int; j int;
  starts int[] := '{}'; ends int[] := '{}';
begin
  if p_breaks is null or jsonb_typeof(p_breaks) = 'null' then return '[]'::jsonb; end if;
  if jsonb_typeof(p_breaks) <> 'array' then
    raise exception 'invalid-argument' using hint = 'Check the ' || p_day || ' breaks.';
  end if;
  for b in select * from jsonb_array_elements(p_breaks) loop
    n := n + 1;
    if jsonb_typeof(b) <> 'object' or (b ->> 'kind') not in ('lunch', 'jumma') then
      raise exception 'invalid-argument' using hint = 'A break must be lunch or Jumma.';
    end if;
    if (b ->> 'kind') = 'jumma' and p_day <> 'fri' then
      raise exception 'invalid-argument' using hint = 'Jumma break is only on Friday.';
    end if;
    if (b ->> 'kind') = any (kinds) then
      raise exception 'invalid-argument' using hint = 'Each break can be added once a day.';
    end if;
    kinds := kinds || (b ->> 'kind');
    if coalesce(b ->> 'start', '') !~ '^([01]\d|2[0-3]):[0-5]\d$' or coalesce(b ->> 'end', '') !~ '^([01]\d|2[0-3]):[0-5]\d$' then
      raise exception 'invalid-argument' using hint = 'Check the ' || p_day || ' break times.';
    end if;
    s := private.hhmm_minutes(b ->> 'start'); e := private.hhmm_minutes(b ->> 'end');
    if e - s < 30 then
      raise exception 'invalid-argument' using hint = 'A break must be at least 30 minutes.';
    end if;
    if s <= lo or e >= hi then
      raise exception 'invalid-argument' using hint = 'The break must be inside ' || p_start || ' – ' || p_end || '.';
    end if;
    starts := starts || s; ends := ends || e;
    out := out || jsonb_build_object('kind', b ->> 'kind', 'start', b ->> 'start', 'end', b ->> 'end');
  end loop;
  if n > 2 or (n > 1 and p_day <> 'fri') then
    raise exception 'invalid-argument' using hint = 'Too many breaks on ' || p_day || '.';
  end if;
  for i in 1 .. coalesce(array_length(starts, 1), 0) loop
    for j in i + 1 .. array_length(starts, 1) loop
      if starts[i] < ends[j] and starts[j] < ends[i] then
        raise exception 'invalid-argument' using hint = 'Lunch overlaps Jumma. Move one of them.';
      end if;
    end loop;
  end loop;
  return out;
end $$;

create or replace function private.clean_schedule(p jsonb) returns jsonb
language plpgsql immutable set search_path = '' as $$
declare k text; s jsonb; out jsonb := '{}'; v_breaks jsonb; v_day jsonb;
begin
  foreach k in array array['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'] loop
    s := coalesce(p, '{}') -> k;
    if s is null or jsonb_typeof(s) <> 'object' then
      out := out || jsonb_build_object(k, null);
      continue;
    end if;
    if coalesce(s ->> 'start', '') !~ '^([01]\d|2[0-3]):[0-5]\d$' or coalesce(s ->> 'end', '') !~ '^([01]\d|2[0-3]):[0-5]\d$'
       or private.hhmm_minutes(s ->> 'end') <= private.hhmm_minutes(s ->> 'start') then
      raise exception 'invalid-argument' using hint = 'Check the ' || k || ' timing: end must be after start.';
    end if;
    v_breaks := private.clean_breaks(k, s ->> 'start', s ->> 'end', s -> 'breaks');
    v_day := jsonb_build_object('start', s ->> 'start', 'end', s ->> 'end');
    if jsonb_array_length(v_breaks) > 0 then v_day := v_day || jsonb_build_object('breaks', v_breaks); end if;
    out := out || jsonb_build_object(k, v_day);
  end loop;
  return out;
end $$;

-- Clinic opening hours (D-92) may carry breaks too (board W-19b: "Closed for" lunch / Jumma).
create or replace function private.valid_clinic_hours(p jsonb) returns boolean
language plpgsql immutable set search_path = '' as $$
declare k text; v jsonb;
begin
  if p is null or jsonb_typeof(p) <> 'object' then return false; end if;
  for k, v in select * from jsonb_each(p) loop
    if k not in ('mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun') then return false; end if;
    if jsonb_typeof(v) = 'null' then continue; end if;
    if jsonb_typeof(v) <> 'object' then return false; end if;
    if coalesce(v ->> 'start', '') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'
       or coalesce(v ->> 'end', '') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'
       or (v ->> 'start') >= (v ->> 'end') then
      return false;
    end if;
    begin
      perform private.clean_breaks(k, v ->> 'start', v ->> 'end', v -> 'breaks');
    exception when others then
      return false;
    end;
  end loop;
  return true;
end $$;
