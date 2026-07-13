-- структуры таблиц для резервного контура (DDL)

create table target_hotels_db (
    room_id bigint primary key,       -- уникальный id номера
    hotel_name varchar(255) not null, -- название отеля
    city varchar(100) not null,       -- город (для быстрого поиска по фильтру)
    price_per_night numeric(10,2),    -- цена за ночь
    room_type varchar(50),            -- люкс, стандарт и т.д.
    max_guests int,                   -- вместимость номера
    hotel_rating numeric(3,2)         -- рейтинг для сортировки top-5
);

create table user_booking_history (
    booking_id bigint primary key,
    user_id bigint not null,
    total_price numeric(10,2),
    nights_count int,
    status varchar(50)                -- 'COMPLETED', 'CANCELLED'
);

create table global_weekly_stats (
    booking_id bigint primary key,
    hotel_id bigint not null,
    hotel_name varchar(255),
    city varchar(100),
    price_per_night numeric(10,2),
    booking_timestamp timestamp,
    status varchar(50)                -- 'CONFIRMED'
);








Далее представлены аналитические SQL-запросы (DML) для извлечения данных из спроектированных таблиц в рамках резервного сценария (Категории А и Б).










-- логика для категории А (авторизованные, подбираем под средний чек по истории)
-- SLA до 500мс, бьем в индексированную таблицу отелей

select 
    r.room_id,
    r.hotel_name,
    r.city,
    r.price_per_night,
    r.room_type
from target_hotels_db r
where r.city = :current_search_city  
  and r.max_guests >= :current_guests_count 
  and r.price_per_night <= (
      -- считаем средний чек по закрытым поездкам, если истории нет -- дефолт 5000
      select coalesce(avg(total_price / nights_count), 5000) 
      from user_booking_history 
      where user_id = :authorized_user_id and status = 'COMPLETED'
  )
order by r.hotel_rating desc
limit 5; 


-- логика для категории Б (новые юзеры, берем топ-10 по популярности за неделю)
-- через оконку ранжируем макро-тренды по локации

with hot_weekly_deals as (
    select 
        hotel_id,
        hotel_name,
        city,
        price_per_night,
        count(booking_id) as bookings_cnt,
        row_number() over (partition by city order by count(booking_id) desc) as popularity_rank
    from global_weekly_stats
    where booking_timestamp >= now() - interval '7 days'
      and status = 'CONFIRMED'
    group by hotel_id, hotel_name, city, price_per_night
)
select 
    hotel_id,
    hotel_name,
    city,
    price_per_night,
    bookings_cnt
from hot_weekly_deals
where city = :current_search_city 
  and popularity_rank <= 10;

