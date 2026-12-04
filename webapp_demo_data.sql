--
-- PostgreSQL database dump
--

\restrict fhZ1YOz2wya1ZF0FgN1hn1zexbZeqh97tfal0CouZBRAiPTDH2Q2Fbl7IHG5p0n

-- Dumped from database version 17.10 (Ubuntu 17.10-1.pgdg22.04+1)
-- Dumped by pg_dump version 18.4 (Ubuntu 18.4-1.pgdg22.04+1)

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Data for Name: app_user; Type: TABLE DATA; Schema: public; Owner: postgres
--

SET SESSION AUTHORIZATION DEFAULT;

ALTER TABLE public.app_user DISABLE TRIGGER ALL;

COPY public.app_user (id, username, password_hash, role, active, failed_login_count, locked_until, created_by, updated_by, created_at, updated_at) FROM stdin;
2	kasir123	scrypt:32768:8:1$pN823rDcPWBL8m0w$5bb7b4d6d04deba8ede0635ce1c4201924a6b52646443aa086799383a956d00036f2069f9e21e85f6ee0fd4e818134f3384a5e98de71cb86d63b81df95cc39e1	staff	t	0	\N	1	1	2026-10-09 02:43:33.447497+00	2026-10-09 03:17:35.911539+00
1	admin	scrypt:32768:8:1$IV7DehVATkWbyioi$86b197a2bc8222796df411a78278bd0bbc34e4038442b68991c527eb54b2ab83f273a0670f06d57ca8622676175e5bb3890759e928a4cd68b107e1682d18bdf1	admin	t	0	\N	\N	\N	2026-10-09 02:42:42.39664+00	2026-10-09 03:34:38.863212+00
\.


ALTER TABLE public.app_user ENABLE TRIGGER ALL;

--
-- Data for Name: equipment; Type: TABLE DATA; Schema: public; Owner: postgres
--

ALTER TABLE public.equipment DISABLE TRIGGER ALL;

COPY public.equipment (id, name, category, status, location, serial_number, quantity, notes, created_at, updated_at, created_by, updated_by) FROM stdin;
1	Switch 1	network	in_use	\N	\N	1	\N	2026-08-21 03:45:54.228037+00	2026-08-21 03:45:54.228037+00	\N	\N
8	test3	spare_part	in_use	Z	11310	4		2026-08-25 14:19:51.088609+00	2026-08-25 14:29:35.066089+00	\N	\N
10	Test4	spare_part	spare	X	1111	1		2026-08-28 01:32:21.13171+00	2026-08-28 01:32:21.13171+00	\N	\N
14	121	storage	maintenance	\N	\N	1	\N	2026-09-06 02:47:11.427363+00	2026-09-06 02:47:11.427363+00	\N	\N
15	Grout	other	in_use	G	123	2	\N	2026-10-09 08:33:38.166338+00	2026-10-09 08:33:46.02205+00	2	1
\.


ALTER TABLE public.equipment ENABLE TRIGGER ALL;

--
-- Data for Name: assignment; Type: TABLE DATA; Schema: public; Owner: postgres
--

ALTER TABLE public.assignment DISABLE TRIGGER ALL;

COPY public.assignment (id, equipment_id, assigned_to, assigned_at, released_at, notes, created_at, updated_at, created_by, updated_by) FROM stdin;
2	8	X	2026-08-27 10:56:00+00	2026-08-28 10:56:00+00	\N	2026-08-28 02:14:30.948224+00	2026-08-28 03:59:23.229971+00	\N	\N
4	8	X	2026-08-31 02:55:00+00	\N	\N	2026-08-30 19:58:25.512446+00	2026-08-30 19:58:25.512446+00	\N	\N
5	10	X	2026-09-02 17:37:00+00	\N	\N	2026-09-02 10:40:09.883077+00	2026-09-02 10:40:09.883077+00	\N	\N
6	15	X	2026-10-30 10:28:00+00	2026-10-30 10:28:00+00	\N	2026-10-30 03:28:56.9305+00	2026-10-30 03:28:56.9305+00	1	1
\.


ALTER TABLE public.assignment ENABLE TRIGGER ALL;

--
-- Data for Name: audit_log; Type: TABLE DATA; Schema: public; Owner: postgres
--

ALTER TABLE public.audit_log DISABLE TRIGGER ALL;

COPY public.audit_log (id, username, action, table_name, row_id, detail, created_at) FROM stdin;
1	admin	create	sale	19	checkout: 1 line(s), total 5000.00, cash	2026-10-30 03:28:17.392995+00
2	admin	update	product	2	changed stock_quantity 92 -> 91 (checkout, sale #19)	2026-10-30 03:28:17.392995+00
3	admin	void	sale	17	voided sale #17, restocked 3 product(s)	2026-10-30 03:28:38.699896+00
4	admin	update	product	2	changed stock_quantity 91 -> 92 (void, sale #17)	2026-10-30 03:28:38.699896+00
5	admin	update	product	4	changed stock_quantity 1 -> 2 (void, sale #17)	2026-10-30 03:28:38.699896+00
6	admin	update	product	15	changed stock_quantity 3 -> 4 (void, sale #17)	2026-10-30 03:28:38.699896+00
7	admin	delete	sale	17	deleted voided sale #17	2026-10-30 03:28:41.384747+00
8	admin	create	assignment	6	created assignment #6	2026-10-30 03:28:56.9305+00
\.


ALTER TABLE public.audit_log ENABLE TRIGGER ALL;

--
-- Data for Name: product; Type: TABLE DATA; Schema: public; Owner: postgres
--

ALTER TABLE public.product DISABLE TRIGGER ALL;

COPY public.product (id, name, category, price, stock_quantity, sku, notes, created_at, updated_at, created_by, updated_by) FROM stdin;
2	Bottled Water	Beverage	5000.00	92	\N	\N	2026-09-15 22:14:26.087505+00	2026-10-30 03:28:38.699896+00	\N	1
4	Sprite	Beverage	11500.00	2	943452	\N	2026-09-15 22:15:53.880235+00	2026-10-30 03:28:38.699896+00	\N	1
15	Tequila	Beverage	1500.00	4	\N	\N	2026-09-18 03:43:32.757774+00	2026-10-30 03:28:38.699896+00	\N	1
1	Instant Noodles	Grocery	12000.00	49	\N	\N	2026-09-15 22:14:26.042473+00	2026-09-16 11:23:18.781691+00	\N	\N
6	Tuna	Fish	100000.00	0	\N	\N	2026-09-16 11:08:27.99009+00	2026-09-16 11:23:18.781691+00	\N	\N
8	DrinkA	Beverage	30000.00	5	\N	\N	2026-09-17 07:04:38.292668+00	2026-09-17 07:04:38.292668+00	\N	\N
11	Salmon Bowl	Food	35000.00	0	\N	\N	2026-09-17 08:28:09.299951+00	2026-09-17 08:28:09.299951+00	\N	\N
12	Salmon Slice	Fish	10000.00	6	\N	\N	2026-09-17 08:28:42.180854+00	2026-09-17 08:30:14.462655+00	\N	\N
13	Rice Bowl	Food	5000.00	0	\N	\N	2026-09-17 08:28:59.589934+00	2026-09-17 08:30:14.462655+00	\N	\N
7	Chips	Snacks	21000.00	4	275444578754	\N	2026-09-16 11:14:53.260878+00	2026-09-17 08:30:57.555162+00	\N	\N
10	Rice	Grocery	80000.00	3	\N	\N	2026-09-17 08:24:50.577564+00	2026-09-17 08:30:57.555162+00	\N	\N
3	Apple	Grocery	8000.00	-1	\N	\N	2026-09-15 22:14:26.113853+00	2026-09-18 02:31:07.970811+00	\N	\N
14	Mojito	Beverage	25000.00	0	\N	\N	2026-09-18 03:42:51.612645+00	2026-09-18 03:42:51.612645+00	\N	\N
9	Salmon	Fish	50000.00	49	\N	\N	2026-09-17 08:24:22.867926+00	2026-09-28 20:34:40.153136+00	\N	\N
\.


ALTER TABLE public.product ENABLE TRIGGER ALL;

--
-- Data for Name: recipe; Type: TABLE DATA; Schema: public; Owner: postgres
--

ALTER TABLE public.recipe DISABLE TRIGGER ALL;

COPY public.recipe (id, menu_item_product_id, ingredient_product_id, quantity_required, created_at, updated_at, created_by, updated_by) FROM stdin;
13	11	13	1	2026-09-18 02:24:28.380883+00	2026-09-18 02:24:28.380883+00	\N	\N
14	11	12	1	2026-09-18 02:24:28.400542+00	2026-09-18 02:24:28.400542+00	\N	\N
16	8	4	1	2026-09-18 02:31:24.309785+00	2026-09-18 02:31:24.309785+00	\N	\N
17	8	3	1	2026-09-18 02:31:24.328947+00	2026-09-18 02:31:24.328947+00	\N	\N
20	14	2	1	2026-09-18 03:43:41.26794+00	2026-09-18 03:43:41.26794+00	\N	\N
21	14	4	1	2026-09-18 03:43:41.286471+00	2026-09-18 03:43:41.286471+00	\N	\N
22	14	15	1	2026-09-18 03:43:41.306169+00	2026-09-18 03:43:41.306169+00	\N	\N
\.


ALTER TABLE public.recipe ENABLE TRIGGER ALL;

--
-- Data for Name: sale; Type: TABLE DATA; Schema: public; Owner: postgres
--

ALTER TABLE public.sale DISABLE TRIGGER ALL;

COPY public.sale (id, total, payment_method, sold_at, created_at, updated_at, created_by, updated_by, voided_at, voided_by) FROM stdin;
2	10000.00	cash	2026-09-15 22:46:23.649632+00	2026-09-15 22:46:23.649632+00	2026-09-15 22:46:23.649632+00	\N	\N	\N	\N
6	198500.00	cash	2026-09-16 11:23:18.781691+00	2026-09-16 11:23:18.781691+00	2026-09-16 11:23:18.781691+00	\N	\N	\N	\N
8	30000.00	cash	2026-09-17 07:11:08.881778+00	2026-09-17 07:11:08.881778+00	2026-09-17 07:11:08.881778+00	\N	\N	\N	\N
10	35000.00	cash	2026-09-17 08:30:14.462655+00	2026-09-17 08:30:14.462655+00	2026-09-17 08:30:14.462655+00	\N	\N	\N	\N
11	8000.00	cash	2026-09-18 02:31:07.970811+00	2026-09-18 02:31:07.970811+00	2026-09-18 02:31:07.970811+00	\N	\N	\N	\N
12	25000.00	cash	2026-09-18 03:44:59.568303+00	2026-09-18 03:44:59.568303+00	2026-09-18 03:44:59.568303+00	\N	\N	\N	\N
14	50000.00	cash	2026-09-28 20:34:40.153136+00	2026-09-28 20:34:40.153136+00	2026-09-28 20:34:40.153136+00	\N	\N	\N	\N
15	5000.00	cash	2026-10-09 03:13:06.993287+00	2026-10-09 03:13:06.993287+00	2026-10-09 03:13:06.993287+00	1	1	\N	\N
16	125000.00	cash	2026-10-09 03:37:41.636283+00	2026-10-09 03:37:41.636283+00	2026-10-09 03:37:41.636283+00	1	1	\N	\N
18	5000.00	cash	2026-10-09 08:33:10.70051+00	2026-10-09 08:33:10.70051+00	2026-10-30 02:26:50.337807+00	2	1	2026-10-30 02:26:50.337807+00	1
19	5000.00	cash	2026-10-30 03:28:17.392995+00	2026-10-30 03:28:17.392995+00	2026-10-30 03:28:17.392995+00	1	1	\N	\N
\.


ALTER TABLE public.sale ENABLE TRIGGER ALL;

--
-- Data for Name: sale_item; Type: TABLE DATA; Schema: public; Owner: postgres
--

ALTER TABLE public.sale_item DISABLE TRIGGER ALL;

COPY public.sale_item (id, sale_id, product_id, quantity, unit_price_at_sale, created_at, updated_at, created_by, updated_by) FROM stdin;
3	2	2	2	5000.00	2026-09-15 22:46:23.649632+00	2026-09-15 22:46:23.649632+00	\N	\N
11	6	1	1	12000.00	2026-09-16 11:23:18.781691+00	2026-09-16 11:23:18.781691+00	\N	\N
12	6	3	1	8000.00	2026-09-16 11:23:18.781691+00	2026-09-16 11:23:18.781691+00	\N	\N
13	6	4	5	11500.00	2026-09-16 11:23:18.781691+00	2026-09-16 11:23:18.781691+00	\N	\N
14	6	6	1	100000.00	2026-09-16 11:23:18.781691+00	2026-09-16 11:23:18.781691+00	\N	\N
15	6	7	1	21000.00	2026-09-16 11:23:18.781691+00	2026-09-16 11:23:18.781691+00	\N	\N
17	8	8	1	30000.00	2026-09-17 07:11:08.881778+00	2026-09-17 07:11:08.881778+00	\N	\N
21	10	11	1	35000.00	2026-09-17 08:30:14.462655+00	2026-09-17 08:30:14.462655+00	\N	\N
22	11	3	1	8000.00	2026-09-18 02:31:07.970811+00	2026-09-18 02:31:07.970811+00	\N	\N
23	12	14	1	25000.00	2026-09-18 03:44:59.568303+00	2026-09-18 03:44:59.568303+00	\N	\N
25	14	9	1	50000.00	2026-09-28 20:34:40.153136+00	2026-09-28 20:34:40.153136+00	\N	\N
26	15	2	1	5000.00	2026-10-09 03:13:06.993287+00	2026-10-09 03:13:06.993287+00	1	1
27	16	14	5	25000.00	2026-10-09 03:37:41.636283+00	2026-10-09 03:37:41.636283+00	1	1
29	18	2	1	5000.00	2026-10-09 08:33:10.70051+00	2026-10-09 08:33:10.70051+00	2	2
30	19	2	1	5000.00	2026-10-30 03:28:17.392995+00	2026-10-30 03:28:17.392995+00	1	1
\.


ALTER TABLE public.sale_item ENABLE TRIGGER ALL;

--
-- Name: app_user_id_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.app_user_id_seq', 2, true);


--
-- Name: assignment_id_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.assignment_id_seq', 6, true);


--
-- Name: audit_log_id_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.audit_log_id_seq', 8, true);


--
-- Name: equipment_id_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.equipment_id_seq', 15, true);


--
-- Name: product_id_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.product_id_seq', 15, true);


--
-- Name: recipe_id_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.recipe_id_seq', 22, true);


--
-- Name: sale_id_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.sale_id_seq', 19, true);


--
-- Name: sale_item_id_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.sale_item_id_seq', 30, true);


--
-- PostgreSQL database dump complete
--

\unrestrict fhZ1YOz2wya1ZF0FgN1hn1zexbZeqh97tfal0CouZBRAiPTDH2Q2Fbl7IHG5p0n

