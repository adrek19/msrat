-- السماح بأكثر من فاتورة لكل اشتراك (فاتورة مستقلة لكل شهر).
-- الفهرس الفريد السابق ux_invoices_sub_live كان يمنع وجود أكثر من فاتورة واحدة
-- بحالة pending/under_review/paid لكل اشتراك، وهو ما يتعارض مع الفواتير الشهرية.
-- يبقى الفهرس غير الفريد idx_invoices_sub على invoices(subscription_id) متاحاً.
-- طُبّق على مشروع Supabase البعيد عبر MCP باسم allow_multiple_invoices_per_subscription.

DROP INDEX IF EXISTS public.ux_invoices_sub_live;
