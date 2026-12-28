-- E-Commerce Customer Churn Analysis (MySQL 8)
-- Run E-Commerce_Customer_churn_db.sql first, then run this script once.
USE ecomm;
SET SQL_SAFE_UPDATES = 0;

-- =============== DATA CLEANING ===============
-- Mean imputation (rounded)
SET @wth   = (SELECT ROUND(AVG(WarehouseToHome)) FROM customer_churn);
SET @hours = (SELECT ROUND(AVG(HourSpendOnApp)) FROM customer_churn);
SET @hike  = (SELECT ROUND(AVG(OrderAmountHikeFromlastYear)) FROM customer_churn);
SET @days  = (SELECT ROUND(AVG(DaySinceLastOrder)) FROM customer_churn);

UPDATE customer_churn SET WarehouseToHome = @wth WHERE WarehouseToHome IS NULL;
UPDATE customer_churn SET HourSpendOnApp = @hours WHERE HourSpendOnApp IS NULL;
UPDATE customer_churn SET OrderAmountHikeFromlastYear = @hike WHERE OrderAmountHikeFromlastYear IS NULL;
UPDATE customer_churn SET DaySinceLastOrder = @days WHERE DaySinceLastOrder IS NULL;

-- Mode imputation
SET @tenure = (SELECT Tenure FROM customer_churn WHERE Tenure IS NOT NULL
               GROUP BY Tenure ORDER BY COUNT(*) DESC LIMIT 1);
SET @coupon = (SELECT CouponUsed FROM customer_churn WHERE CouponUsed IS NOT NULL
               GROUP BY CouponUsed ORDER BY COUNT(*) DESC LIMIT 1);
SET @orders = (SELECT OrderCount FROM customer_churn WHERE OrderCount IS NOT NULL
               GROUP BY OrderCount ORDER BY COUNT(*) DESC LIMIT 1);

UPDATE customer_churn SET Tenure = @tenure WHERE Tenure IS NULL;
UPDATE customer_churn SET CouponUsed = @coupon WHERE CouponUsed IS NULL;
UPDATE customer_churn SET OrderCount = @orders WHERE OrderCount IS NULL;

-- Outliers
DELETE FROM customer_churn WHERE WarehouseToHome > 100;

-- Inconsistencies
UPDATE customer_churn SET PreferredLoginDevice = 'Mobile Phone' WHERE PreferredLoginDevice = 'Phone';
UPDATE customer_churn SET PreferedOrderCat = 'Mobile Phone' WHERE PreferedOrderCat = 'Mobile';
UPDATE customer_churn SET PreferredPaymentMode = 'Cash on Delivery' WHERE PreferredPaymentMode = 'COD';
UPDATE customer_churn SET PreferredPaymentMode = 'Credit Card' WHERE PreferredPaymentMode = 'CC';

-- =============== DATA TRANSFORMATION ===============
ALTER TABLE customer_churn
    RENAME COLUMN PreferedOrderCat TO PreferredOrderCat,
    RENAME COLUMN HourSpendOnApp TO HoursSpentOnApp;

ALTER TABLE customer_churn
    ADD COLUMN ComplaintReceived VARCHAR(3),
    ADD COLUMN ChurnStatus VARCHAR(10);

UPDATE customer_churn
SET ComplaintReceived = IF(Complain = 1, 'Yes', 'No'),
    ChurnStatus = IF(Churn = 1, 'Churned', 'Active');

ALTER TABLE customer_churn DROP COLUMN Churn, DROP COLUMN Complain;

-- =============== EXPLORATION AND ANALYSIS ===============
-- Q1. Churned and active customer counts
SELECT ChurnStatus, COUNT(*) AS Customers FROM customer_churn GROUP BY ChurnStatus;

-- Q2. Average tenure and total cashback of churned customers
SELECT ROUND(AVG(Tenure), 2) AS AvgTenure, SUM(CashbackAmount) AS TotalCashback
FROM customer_churn WHERE ChurnStatus = 'Churned';

-- Q3. Percentage of churned customers who complained
SELECT ROUND(100 * AVG(ComplaintReceived = 'Yes'), 2) AS PctComplained
FROM customer_churn WHERE ChurnStatus = 'Churned';

-- Q4. City tier with most churned Laptop & Accessory customers
SELECT CityTier, COUNT(*) AS ChurnedCustomers FROM customer_churn
WHERE ChurnStatus = 'Churned' AND PreferredOrderCat = 'Laptop & Accessory'
GROUP BY CityTier ORDER BY ChurnedCustomers DESC LIMIT 1;

-- Q5. Most preferred payment mode among active customers
SELECT PreferredPaymentMode, COUNT(*) AS Customers FROM customer_churn
WHERE ChurnStatus = 'Active'
GROUP BY PreferredPaymentMode ORDER BY Customers DESC LIMIT 1;

-- Q6. Total order amount hike: single customers preferring mobile phones
SELECT SUM(OrderAmountHikeFromlastYear) AS TotalHike FROM customer_churn
WHERE MaritalStatus = 'Single' AND PreferredOrderCat = 'Mobile Phone';

-- Q7. Average devices registered for UPI users
SELECT ROUND(AVG(NumberOfDeviceRegistered), 2) AS AvgDevices
FROM customer_churn WHERE PreferredPaymentMode = 'UPI';

-- Q8. City tier with the most customers
SELECT CityTier, COUNT(*) AS Customers FROM customer_churn
GROUP BY CityTier ORDER BY Customers DESC LIMIT 1;

-- Q9. Gender that used the most coupons
SELECT Gender, SUM(CouponUsed) AS TotalCoupons FROM customer_churn
GROUP BY Gender ORDER BY TotalCoupons DESC LIMIT 1;

-- Q10. Customers and maximum app hours per order category
SELECT PreferredOrderCat, COUNT(*) AS Customers, MAX(HoursSpentOnApp) AS MaxHours
FROM customer_churn GROUP BY PreferredOrderCat;

-- Q11. Total order count: credit card users with the maximum satisfaction score
SELECT SUM(OrderCount) AS TotalOrders FROM customer_churn
WHERE PreferredPaymentMode = 'Credit Card'
  AND SatisfactionScore = (SELECT MAX(SatisfactionScore) FROM customer_churn);

-- Q12. Average satisfaction score of customers who complained
SELECT ROUND(AVG(SatisfactionScore), 2) AS AvgScore
FROM customer_churn WHERE ComplaintReceived = 'Yes';

-- Q13. Order categories among customers who used more than 5 coupons
SELECT DISTINCT PreferredOrderCat FROM customer_churn WHERE CouponUsed > 5;

-- Q14. Top 3 order categories by average cashback
SELECT PreferredOrderCat, ROUND(AVG(CashbackAmount), 2) AS AvgCashback
FROM customer_churn GROUP BY PreferredOrderCat
ORDER BY AvgCashback DESC LIMIT 3;

-- Q15. Payment modes with average tenure of 10 months (rounded) and over 500 orders
SELECT PreferredPaymentMode, ROUND(AVG(Tenure)) AS AvgTenure, SUM(OrderCount) AS TotalOrders
FROM customer_churn GROUP BY PreferredPaymentMode
HAVING ROUND(AVG(Tenure)) = 10 AND SUM(OrderCount) > 500;

-- Q16. Churn breakdown by distance category
SELECT CASE
           WHEN WarehouseToHome <= 5  THEN 'Very Close Distance'
           WHEN WarehouseToHome <= 10 THEN 'Close Distance'
           WHEN WarehouseToHome <= 15 THEN 'Moderate Distance'
           ELSE 'Far Distance'
       END AS DistanceCategory,
       ChurnStatus, COUNT(*) AS Customers
FROM customer_churn
GROUP BY DistanceCategory, ChurnStatus
ORDER BY MIN(WarehouseToHome), ChurnStatus;

-- Q17. Married, City Tier 1, above-average order count
SELECT * FROM customer_churn
WHERE MaritalStatus = 'Married' AND CityTier = 1
  AND OrderCount > (SELECT AVG(OrderCount) FROM customer_churn);

-- Q18a. Customer returns table
CREATE TABLE customer_returns (
    ReturnID     INT PRIMARY KEY,
    CustomerID   INT,
    ReturnDate   DATE,
    RefundAmount INT
);

INSERT INTO customer_returns VALUES
    (1001, 50022, '2023-01-01', 2130),
    (1002, 50316, '2023-01-23', 2000),
    (1003, 51099, '2023-02-14', 2290),
    (1004, 52321, '2023-03-08', 2510),
    (1005, 52928, '2023-03-20', 3000),
    (1006, 53749, '2023-04-17', 1740),
    (1007, 54206, '2023-04-21', 3250),
    (1008, 54838, '2023-04-30', 1990);

-- Q18b. Returns from churned customers who complained
SELECT r.ReturnID, r.ReturnDate, r.RefundAmount, c.*
FROM customer_returns r
JOIN customer_churn c ON c.CustomerID = r.CustomerID
WHERE c.ChurnStatus = 'Churned' AND c.ComplaintReceived = 'Yes';
