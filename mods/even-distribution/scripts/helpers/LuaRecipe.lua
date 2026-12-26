local recipe = scripts.helpers
local util = scripts.util

-- Helper functions for LuaRecipe --

function recipe:ingredientcount(item) -- get count of a specific item in recipe ingredients
    if self:is("valid") then
		for __,ingredient in pairs(self.ingredients) do
			if ingredient.type == "item" and ingredient.name == item then return ingredient.amount end
		end
    end
    
	return 0
end

function recipe:productcount(item) -- get count of a specific item in recipe products
    if self:is("valid") then
		for __,product in pairs(self.products) do
            if product.name == item then
                local count = util.itemProductCount(product)
                if count > 0 then return count end
            end
		end
    end
    
	return 0
end

function recipe:hasIngredient(item)
    return self:ingredientcount(item) > 0
end

function recipe:hasProduct(item)
    return self:productcount(item) > 0
end

function recipe:ingredientmap() -- ingredient table: item name --> amount
	local ingredients = {}
    
    if self:is("valid") then
        for __,ingredient in pairs(self.ingredients) do
            if ingredient.type == "item" then ingredients[ingredient.name] = ingredient.amount end
        end
	end
	
	return ingredients
end

function recipe:productmap() -- same first possible row as productcount; do not sum mutually exclusive rolls
	local products = {}
    
    if self:is("valid") then
        for __,product in pairs(self.products) do
            if not products[product.name] then
                local count = util.itemProductCount(product)
                if count > 0 then products[product.name] = count end
            end
        end
	end
	
	return products
end