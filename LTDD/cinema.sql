
/* =========================================================
   CINEMA MINI - BOOTSTRAP SQL (SQL Server)
   Creates schema + seed data so the project can run quickly
   Tested on Microsoft SQL Server.
   ========================================================= */

-- Drop & recreate database (OPTIONAL)
IF DB_ID('CinemaMini') IS NOT NULL
BEGIN
    ALTER DATABASE CinemaMini SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE CinemaMini;
END
GO

CREATE DATABASE CinemaMini;
GO

USE CinemaMini;
GO

/* ============== Tables ============== */

-- Users (simplified)
CREATE TABLE Users(
  User_ID        INT           IDENTITY(1,1) PRIMARY KEY,
  Email          NVARCHAR(200) NOT NULL UNIQUE,
  Password_Hash  NVARCHAR(200) NULL,
  Name           NVARCHAR(200) NULL,
  Created_At     DATETIME2     NOT NULL DEFAULT SYSUTCDATETIME()
);

-- Cinemas
CREATE TABLE Cinemas(
  Cinema_ID   VARCHAR(20)   PRIMARY KEY,
  Name        NVARCHAR(200) NOT NULL,
  Address     NVARCHAR(300) NULL
);

-- Screens
CREATE TABLE Screens(
  Screen_ID   VARCHAR(20)   PRIMARY KEY,
  Cinema_ID   VARCHAR(20)   NOT NULL,
  Name        NVARCHAR(50)  NOT NULL,
  CONSTRAINT FK_Screens_Cinemas FOREIGN KEY (Cinema_ID) REFERENCES Cinemas(Cinema_ID)
);

-- Movies
CREATE TABLE Movies(
  Movie_ID      VARCHAR(20)     PRIMARY KEY,
  Title         NVARCHAR(200)   NOT NULL,
  Summary       NVARCHAR(500)   NULL,
  Duration_Min  INT             NOT NULL DEFAULT 100,
  Age_Rating    INT             NOT NULL DEFAULT 13,
  Poster_URL    NVARCHAR(300)   NULL,
  Banner_URL    NVARCHAR(300)   NULL,
  Trailer_URL   NVARCHAR(500)   NULL,
  Release_Date  DATE            NULL,
  Status        BIT             NOT NULL DEFAULT 1, -- 1 = Now showing; 0 = Upcoming
  Genres        NVARCHAR(200)   NULL,
  Director_Name NVARCHAR(200)   NULL,
  Cast_Names    NVARCHAR(400)   NULL,
  Languages     NVARCHAR(200)   NULL
);

-- ShowTimes
CREATE TABLE ShowTimes(
  ShowTime_ID  VARCHAR(30)   PRIMARY KEY,
  Movie_ID     VARCHAR(20)   NOT NULL,
  Screen_ID    VARCHAR(20)   NOT NULL,
  Start_Time   DATETIME2     NOT NULL,
  End_Time     DATETIME2     NOT NULL,
  Status       INT           NOT NULL DEFAULT 1, -- 1 active
  CONSTRAINT FK_ShowTimes_Movies  FOREIGN KEY (Movie_ID)  REFERENCES Movies(Movie_ID),
  CONSTRAINT FK_ShowTimes_Screens FOREIGN KEY (Screen_ID) REFERENCES Screens(Screen_ID)
);

-- Seats (static per screen)
CREATE TABLE Seats(
  Seat_ID     VARCHAR(30)   PRIMARY KEY,
  Screen_ID   VARCHAR(20)   NOT NULL,
  Row_Label   VARCHAR(5)    NOT NULL,
  Col_Index   INT           NOT NULL,
  Seat_Type   INT           NOT NULL DEFAULT 1, -- 1=Normal,2=VIP,3=Couple (for info only)
  Base_Price  INT           NOT NULL DEFAULT 70000,
  CONSTRAINT FK_Seats_Screens FOREIGN KEY (Screen_ID) REFERENCES Screens(Screen_ID)
);
CREATE INDEX IX_Seats_Screen ON Seats(Screen_ID);

-- Payments
CREATE TABLE Payments(
  Payment_ID        VARCHAR(40)    PRIMARY KEY,
  User_ID           INT            NOT NULL,
  Payment_Method_ID VARCHAR(40)    NOT NULL, -- e.g. VNPAY
  Total_Amount      INT            NOT NULL,
  Currency          CHAR(3)        NOT NULL DEFAULT 'VND',
  Status            INT            NOT NULL DEFAULT 0, -- 0 pending, 1 success, 2 failed
  Provider_Txn_ID   NVARCHAR(100)  NULL,
  Provider_Order_No NVARCHAR(MAX)  NULL, -- payload json
  Created_At        DATETIME2      NOT NULL DEFAULT SYSUTCDATETIME(),
  Paid_At           DATETIME2      NULL,
  CONSTRAINT FK_Payments_Users FOREIGN KEY (User_ID) REFERENCES Users(User_ID)
);

-- Tickets
CREATE TABLE Tickets(
  Ticket_ID     VARCHAR(40)  PRIMARY KEY,
  User_ID       INT          NOT NULL,
  ShowTime_ID   VARCHAR(30)  NOT NULL,
  Seat_ID       VARCHAR(30)  NOT NULL,
  Price_Paid    INT          NOT NULL,
  Payment_ID    VARCHAR(40)  NOT NULL,
  Status        INT          NOT NULL DEFAULT 1, -- 1 issued
  QR_Image      VARBINARY(MAX) NULL,
  QR_Payload    NVARCHAR(512)  NULL,
  Issued_At     DATETIME2      NOT NULL DEFAULT SYSUTCDATETIME(),
  CONSTRAINT FK_Tickets_User      FOREIGN KEY (User_ID)     REFERENCES Users(User_ID),
  CONSTRAINT FK_Tickets_ShowTimes FOREIGN KEY (ShowTime_ID) REFERENCES ShowTimes(ShowTime_ID),
  CONSTRAINT FK_Tickets_Seat      FOREIGN KEY (Seat_ID)     REFERENCES Seats(Seat_ID),
  CONSTRAINT FK_Tickets_Payment   FOREIGN KEY (Payment_ID)  REFERENCES Payments(Payment_ID)
);
CREATE INDEX IX_Tickets_ShowTime ON Tickets(ShowTime_ID);

-- Snacks
CREATE TABLE Snacks(
  Snack_ID   VARCHAR(20)   PRIMARY KEY,
  Name       NVARCHAR(200) NOT NULL,
  Price      INT           NOT NULL,
  Image_URL  NVARCHAR(300) NULL,
  Is_Active  BIT           NOT NULL DEFAULT 1
);

-- Ticket_Snacks (lines attached to Payment)
CREATE TABLE Ticket_Snacks(
  Ticket_Snack_ID VARCHAR(40) PRIMARY KEY,
  Payment_ID      VARCHAR(40) NOT NULL,
  Snack_ID        VARCHAR(20) NOT NULL,
  Quantity        INT         NOT NULL,
  Line_Total      INT         NOT NULL,
  Size            NVARCHAR(50) NULL,
  CONSTRAINT FK_TSnack_Payment FOREIGN KEY (Payment_ID) REFERENCES Payments(Payment_ID),
  CONSTRAINT FK_TSnack_Snack   FOREIGN KEY (Snack_ID)   REFERENCES Snacks(Snack_ID)
);

GO

/* ============== Seed data ============== */

-- one cinema + one screen
INSERT INTO Cinemas(Cinema_ID, Name, Address) VALUES
('CINE01', N'Cinestar Quốc Thanh (TP.HCM)', N'271 Nguyễn Trãi, Quận 1, TP.HCM');

INSERT INTO Screens(Screen_ID, Cinema_ID, Name) VALUES
('SCR001', 'CINE01', N'Phòng 05');

-- movie per your data
INSERT INTO Movies(Movie_ID, Title, Summary, Duration_Min, Age_Rating, Poster_URL, Banner_URL, Trailer_URL, Release_Date, Status, Genres, Director_Name, Cast_Names, Languages)
VALUES
('MOV001',
 N'CHÚ THUẬT HỒI CHIẾN: HOÀI NGỌC / NGỌC CHIẾT – THE MOVIE',
 N'Phim hành động – siêu nhiên.',
 110,
 13,
 N'assets/img_1.png',
 NULL,
 N'https://youtu.be/cPs3j9LNCjY?si=f2kb5oScXuXfhHXI',
 '2025-10-30',
 1,
 N'Hoạt Hình – Hành động – Siêu nhiên',
 N'Shouta Goshozono',
 N'Satoru Gojo, Suguru Geto, Yuta Okkotsu',
 N'Tiếng Nhật – Phụ đề Tiếng Việt, Tiếng Anh'
);

-- showtime for that movie
INSERT INTO ShowTimes(ShowTime_ID, Movie_ID, Screen_ID, Start_Time, End_Time, Status) VALUES
('ST202510311520', 'MOV001', 'SCR001', '2025-10-31T15:20:00', '2025-10-31T17:10:00', 1);

-- seats for screen SCR001
-- Rows A-C: Normal 70k
-- Rows D-E: VIP 90k
-- Row N: Couple 105k (pairs 1-2, 3-4, ...)
DECLARE @r CHAR(1);
DECLARE @c INT;

-- A-C
SET @r='A';
WHILE @r <= 'C'
BEGIN
  SET @c=1;
  WHILE @c <= 12
  BEGIN
    INSERT INTO Seats(Seat_ID, Screen_ID, Row_Label, Col_Index, Seat_Type, Base_Price)
    VALUES (CONCAT(@r, RIGHT('00'+CAST(@c AS VARCHAR(2)),2)), 'SCR001', @r, @c, 1, 70000);
    SET @c = @c + 1;
  END
  SET @r = CHAR(ASCII(@r)+1);
END

-- D-E VIP
SET @r='D';
WHILE @r <= 'E'
BEGIN
  SET @c=1;
  WHILE @c <= 12
  BEGIN
    INSERT INTO Seats(Seat_ID, Screen_ID, Row_Label, Col_Index, Seat_Type, Base_Price)
    VALUES (CONCAT(@r, RIGHT('00'+CAST(@c AS VARCHAR(2)),2)), 'SCR001', @r, @c, 2, 90000);
    SET @c = @c + 1;
  END
  SET @r = CHAR(ASCII(@r)+1);
END

-- Couple row N
SET @r='N';
SET @c=1;
WHILE @c <= 12
BEGIN
  INSERT INTO Seats(Seat_ID, Screen_ID, Row_Label, Col_Index, Seat_Type, Base_Price)
  VALUES (CONCAT(@r, RIGHT('00'+CAST(@c AS VARCHAR(2)),2)), 'SCR001', @r, @c, 3, 105000);
  SET @c = @c + 1;
END

-- Snacks
INSERT INTO Snacks(Snack_ID, Name, Price, Image_URL, Is_Active) VALUES
('SN01', N'Combo Gấu', 119000, N'https://i.imgur.com/0Q6r5mH.png', 1),
('SN02', N'Bắp ngọt', 45000, NULL, 1),
('SN03', N'Nước ngọt 500ml', 25000, NULL, 1);

-- Done!
SELECT 'OK' AS status, COUNT(*) AS movies FROM Movies;
