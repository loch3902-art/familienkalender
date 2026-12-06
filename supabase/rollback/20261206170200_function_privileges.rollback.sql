-- Rückfall zu Punkt 4: alten Zustand wiederherstellen (PUBLIC darf ausführen)
begin;
grant execute on function public.create_family(text)         to public;
grant execute on function public.create_family_invite(uuid)  to public;
grant execute on function public.join_family(text)           to public;
grant execute on function public.is_family_member(uuid)      to public;
-- can_add_self_to_family war schon vorher nicht für PUBLIC freigegeben
commit;
