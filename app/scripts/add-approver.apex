// Adds the running user to the ESM Discount Approvals queue (the deal desk for custom quote discounts), if not already in it.
Group g = [SELECT Id FROM Group WHERE DeveloperName = 'ESM_Discount_Approvals' AND Type = 'Queue' LIMIT 1];
if ([SELECT COUNT() FROM GroupMember WHERE GroupId = :g.Id AND UserOrGroupId = :UserInfo.getUserId()] == 0)
    insert new GroupMember(GroupId = g.Id, UserOrGroupId = UserInfo.getUserId());
System.debug('CHECK Approval queue ESM Discount Approvals ready');
