-- Rückfall zu Punkt 7: exakt die bisherigen Richtlinien wiederherstellen
begin;

drop policy "Family members can view events"   on public.calendar_events;
drop policy "Family members can add events"    on public.calendar_events;
drop policy "Family members can update events" on public.calendar_events;
drop policy "Family members can delete events" on public.calendar_events;
create policy "Family members can view events" on public.calendar_events
  for select to authenticated using (is_family_member(family_id));
create policy "Family members can add events" on public.calendar_events
  for insert to authenticated with check (is_family_member(family_id) and (created_by = auth.uid()));
create policy "Family members can update events" on public.calendar_events
  for update to authenticated using (is_family_member(family_id)) with check (is_family_member(family_id));
create policy "Family members can delete events" on public.calendar_events
  for delete to authenticated using (is_family_member(family_id));

drop policy "Family members can view families"   on public.families;
drop policy "Family members can update families" on public.families;
drop policy "Users can create families"          on public.families;
create policy "Family members can view families" on public.families
  for select to authenticated using (is_family_member(id));
create policy "Family members can update families" on public.families
  for update to authenticated using (is_family_member(id)) with check (is_family_member(id));
create policy "Users can create families" on public.families
  for insert to authenticated with check (created_by = auth.uid());

drop policy "Family members can view members"        on public.family_members;
drop policy "Users can add themselves to own family" on public.family_members;
create policy "Family members can view members" on public.family_members
  for select to authenticated using (is_family_member(family_id));
create policy "Users can add themselves to own family" on public.family_members
  for insert to authenticated with check ((user_id = auth.uid()) and can_add_self_to_family(family_id));

drop policy "Users can view own push subscriptions"     on public.push_subscriptions;
drop policy "Users can register own push subscriptions" on public.push_subscriptions;
drop policy "Users can update own push subscriptions"   on public.push_subscriptions;
drop policy "Users can delete own push subscriptions"   on public.push_subscriptions;
create policy "Users can view own push subscriptions" on public.push_subscriptions
  for select to authenticated using (user_id = auth.uid());
create policy "Users can register own push subscriptions" on public.push_subscriptions
  for insert to authenticated with check ((user_id = auth.uid()) and (exists (
    select 1 from family_members
    where family_members.family_id = push_subscriptions.family_id and family_members.user_id = auth.uid())));
create policy "Users can update own push subscriptions" on public.push_subscriptions
  for update to authenticated using (user_id = auth.uid()) with check ((user_id = auth.uid()) and (exists (
    select 1 from family_members
    where family_members.family_id = push_subscriptions.family_id and family_members.user_id = auth.uid())));
create policy "Users can delete own push subscriptions" on public.push_subscriptions
  for delete to authenticated using (user_id = auth.uid());

drop function if exists public.my_family_ids();

commit;
